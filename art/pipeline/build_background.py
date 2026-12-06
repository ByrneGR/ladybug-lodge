"""Builds the terrarium background and the game palette from the painted source.

    python art/pipeline/build_background.py           # rebuild everything
    python art/pipeline/build_background.py --check   # only verify outputs use the palette

Steps:
1. Snap `art/source/terrarium_sunset.webp` (1024 x 1536, drawn on a loose
   ~5.8 px grid) onto its true pixel grid: 176 x 264 native pixels. Each native
   pixel takes the median of the middle of its cell, so blurry cell edges from
   the upscale don't leak in.
2. Pick a palette of PALETTE_SIZE colors (seeded k-means, so reruns match) and
   lock every pixel to it.
3. Draw the room around the jar (`room.png`): wall planks, the window's top
   rail and the shelf the jar sits on, using only palette colors, so phones
   taller or wider than 2:3 see more wall instead of a cropped jar.
   Before that, the window moves to be centered over the jar
   (`center_window`) and the town's church steeple, too fine to survive the
   snap, is drawn by hand (`draw_steeple`). The lower panes are snapped
   again at the town's own grid offset (`resnap_town`), and the town's
   roof outlines and shaded walls step darker (`darken_town`), so its
   houses read as houses.
4. Split the clouds from the sky (`split_clouds`): the cloud pixels go to
   `terrarium_clouds.png` (tapered where a pane's side cuts them), the sky
   behind them is filled with its own colors, and the sky they may drift
   over goes to `terrarium_sky.png`, a mask. The game slides the clouds
   sideways (`CloudLayer`). The far hills' ridge and the sky above it are
   cut to `terrarium_haze.png` (`cut_haze`), whose rows the game shimmers
   (`HazeShimmer`).
5. Make the floor fine (`fine_floor`, COARSE fine pixels to a coarse one
   each way): the floor painting snapped again at the fine grid where it shows
   (`floor_mask`) and redrawn as pixel art (`floor_polish.polish`); the rest
   of `terrarium.png` (the window, the glass outline, the shelf) is the art
   above doubled. The clouds, sky, haze and room are doubled too, so
   every image is at fine pixels.
6. Write the palette as JSON, a swatch PNG and `lib/art/palette.dart`.

Rerun this rather than editing its outputs.
"""

from __future__ import annotations

import colorsys
import json
import shutil
import subprocess
import sys
from pathlib import Path

import numpy as np
from PIL import Image
from scipy import ndimage
from scipy.cluster.vq import kmeans2

import build_lighting
import floor_polish

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / "art/source/terrarium_sunset.webp"
FLOOR = ROOT / "art/source/terrarium_floor.webp"
OUT_ART = ROOT / "assets/images/terrarium.png"
OUT_ROOM = ROOT / "assets/images/room.png"
OUT_CLOUDS = ROOT / "assets/images/terrarium_clouds.png"
OUT_SKY = ROOT / "assets/images/terrarium_sky.png"
OUT_HAZE = ROOT / "assets/images/terrarium_haze.png"
OUT_JSON = ROOT / "art/palette/palette.json"
OUT_SWATCH = ROOT / "art/palette/palette.png"
OUT_DART = ROOT / "lib/art/palette.dart"

# Fine pixels to a coarse one: the painting is snapped at its own grid,
# coarse pixels (`snap`), and everything but the floor is worked on there
# (the window, the town, the clouds, the room); the floor is snapped at the
# fine grid (`fine_floor`), and the rest is written doubled, so every image
# is at the game's pixel. Constants below are in coarse pixels unless they
# say otherwise; those kept in step with Dart are in fine pixels.
COARSE = 2
# The art's size in fine pixels. Keep in step with `TerrariumArt.size` in Dart.
ART_W, ART_H = 352, 528
# The coarse grid it's snapped on.
GRID_W, GRID_H = ART_W // COARSE, ART_H // COARSE
# The room around it, and where the art sits in it, in fine pixels. Keep in
# step with `TerrariumArt.roomSize` and `TerrariumArt.origin`.
ROOM_W, ROOM_H = 432, 960
ART_X, ART_Y = 40, 216
PALETTE_SIZE = 48
SEED = 7
# A warm cream ramp, darkest first, for sprites: mushroom spots and stems,
# eyes, wing highlights. The background has nothing this light, so it isn't
# in the k-means colors; it's added after them and never used to lock the
# background or the room, which stay exactly as they were.
CREAM = [(0xC4, 0x9A, 0x7E), (0xDD, 0xB6, 0x93), (0xEF, 0xD2, 0xA8), (0xFC, 0xEB, 0xC8)]
# One dark purple for the town's roof outlines (`darken_town`), darker
# than any color the painting gives the town. Added after the k-means
# colors (so no other color's name or place moves), never used to lock
# the background, and no other color steps into it when lit.
INK = [(0x5C, 0x36, 0x66)]
# Pale pinks, darkest first, for sprites: the highlights of rosy things
# (mushroom caps) lit by the sun. The background's lightest roses are as
# light as its pinks go, so a lit cap would otherwise step into orange glow.
# Added after everything else, kept out of the lock, and no background
# color steps into it (only the sprite ramps do: `build_plants.py`).
BLUSH = [(0xF8, 0x96, 0xA4), (0xFB, 0xB0, 0xB8), (0xFD, 0xCA, 0xC8)]
# Deep warm pinks, darkest first, for sprites: a mushroom cap a step darker
# than the background's roses (`TONES` in `build_plants.py`). The roses
# darker than rose7 turn purple, so these keep the cap pink. Added last,
# kept out of the lock, and no background color steps into them.
CORAL = [(0xC9, 0x5F, 0x6C), (0xE0, 0x68, 0x78)]
# A ladybug's glossy red shell, darkest first, for sprites: the
# background's reds are browns (wood) or pinks (rose), and a shell in
# either reads as a bead. Added last, kept out of the lock, and no
# background color steps into it.
SHELL = [(0x7A, 0x1F, 0x26), (0xA2, 0x27, 0x2B), (0xC9, 0x36, 0x30), (0xE8, 0x4B, 0x34), (0xFB, 0x6A, 0x3C)]
# A bug's dark plum-brown, darkest first, for sprites: its outline, head,
# spots and legs. Darker than anything in the background (wood0 is a
# mid brown), so a bug's line art reads at its size. Added last, kept out
# of the lock, and no background color steps into it.
CHITIN = [(0x2A, 0x16, 0x1C), (0x42, 0x19, 0x20), (0x5C, 0x2A, 0x33), (0x7E, 0x40, 0x49)]
# Colors added by hand after the k-means colors, kept out of the lock.
EXTRA_FAMILIES = ("cream", "ink", "blush", "coral", "shell", "chitin")

# Window geometry in the art (native pixels), measured from the snapped art.
# The painting has the window a little right of the jar's middle; it's
# moved left by WINDOW_SHIFT so both are centered (`center_window`).
SOURCE_WINDOW_LEFT, SOURCE_WINDOW_RIGHT = 18, 172  # outer edges of the frame
WINDOW_SHIFT = 7
WINDOW_LEFT, WINDOW_RIGHT = SOURCE_WINDOW_LEFT - WINDOW_SHIFT, SOURCE_WINDOW_RIGHT - WINDOW_SHIFT
# The glass outline's colors, and how near its edge they're looked for;
# those pixels stay put when the window moves.
GLASS_OUTLINE = [(180, 127, 101), (163, 113, 94), (206, 140, 105)]
GLASS_EDGE = 3
# The church steeple in the town, placed by hand (`draw_steeple`): in the
# painting it's only about 4 native pixels wide and its pixels sit off the
# even grid, so snapping loses the spire and the window. The scene's haze
# and grade lift its colors close together, so they're kept well apart: a
# dark spire, a ledge that catches the light, and a tower lit on the left
# (toward the sun) and shaded on the right. Its window glows like the town's
# (`TerrariumArt.townWindows`). Top-left in the art after the window moves;
# '.' keeps the snapped pixel, 's' is the sky (the pixel left of the
# steeple on that row), painted over what's left of the snapped tower.
STEEPLE_AT = (121, 96)
STEEPLE = [
    "...ds..",  # the finial
    "...ds..",
    "...ds..",
    "..ddd..",  # the spire
    "..ddd..",
    ".ddddd.",
    "LLLLLLL",  # the ledge
    ".lrrre.",  # the tower, its lit window at (124, 104..105)
    ".lrgre.",
    ".lrgre.",
    ".lrrre.",
    ".lrrre.",
    ".lrrre.",
]
STEEPLE_COLORS = {
    "d": "ink0",  # the spire, as dark as the town's roof outlines
    "L": "rose4",  # the ledge, catching the light
    "l": "rose2",  # the tower's lit side
    "r": "rose1",  # the tower
    "e": "dusk0",  # its shaded side, as dark as the town's
    "g": "glow3",  # the window
}
# The lower panes' columns in the art after the window moves (their
# glass, inside the frame), and their rows. Keep in step with
# `TerrariumArt.windowPanes`.
LOWER_PANES = [(17, 79), (93, 160)]
LOWER_PANE_ROWS = (57, 119)
# The painting's town sits off the even grid: its pixel edges fall about
# half a cell right and a quarter cell down from where `snap` cuts, so
# every sample straddled two painted pixels and the one-pixel roof lines
# and window bars were lost. The lower panes are snapped again this many
# source pixels over (x, y), the offset that matches the town best (fitted
# by least squares over both panes' town rows; the painting's grid wanders
# from house to house, so one offset is as close as it gets).
TOWN_GRID_OFFSET = (2.84, 1.59)
# The town's rows in the lower panes, and how its darkest colors step down
# there: in the painting its roof outlines are hardly darker than the walls,
# so the houses ran together into the hill behind them. The darkest steps
# to ink only along the tops of dark shapes (TOWN_OUTLINE: the pixel above
# is lighter), the roof lines; inside a dark mass, like the strip of ground
# under the houses, it stays, or the town's foot turns into a heavy band.
TOWN_ROWS = (94, 119)
TOWN_DARKEN = {"dusk1": "dusk0", "rose0": "dusk0"}
TOWN_OUTLINE = ("dusk0", "ink0")
# The clouds drift across the sky in the game (`CloudLayer`), so they're
# split from the painted sky (`split_clouds`): the cloud pixels go to their
# own layer and the sky behind them is filled with the sky's own colors.
# The window panes, as (left, top, right, bottom), in fine pixels. Keep in
# step with `TerrariumArt.windowPanes`.
PANES = [(34, 0, 158, 84), (186, 0, 320, 84), (34, 114, 158, 238), (186, 114, 320, 238)]
# Each row of panes the clouds drift along: its panes (indexes into PANES,
# left to right) and its rows, from the top to just above the far hills,
# in fine pixels. Keep in step with `TerrariumArt.cloudBands`.
CLOUD_BANDS = [((0, 1), (0, 84)), ((2, 3), (114, 198))]
# The sky's gradient, top to horizon: in each pane's row the sky is the
# darkest of these that fills at least SKY_SHARE of the row, dithered with
# the next one down if that does too; every other of these (and
# CLOUD_ONLY) is cloud. Clouds at sunset are lighter than the sky behind.
SKY_RAMP = ["dusk2", "dusk3", "dusk4", "rose4", "rose5", "rose6", "rose7", "rose9", "glow1", "glow2", "glow3"]
CLOUD_ONLY = ["rose8"]
SKY_SHARE = 0.15
# Clouds cut off by a pane's side would show their cut end as they drift
# out from behind the frame, so within this many columns of a side they
# narrow to a wisp (`taper_clouds`).
CLOUD_TAPER = 5
# The haze over the far hills shimmers in the game (`HazeShimmer`): their
# ridge and the sky just above it, in the lower panes' HAZE_ROWS (below
# the clouds' band), are cut to their own layer (`cut_haze`), whose rows
# the game slides a little. Only the hills' and the sky's colors
# (HAZE_COLORS), never the town's, and never the steeple (STEEPLE_AT).
# In fine pixels. Keep in step with `TerrariumArt.hazeShimmer`.
HAZE_ROWS = (198, 214)
HAZE_COLORS = ["glow1", "glow2", "glow3", "dusk4", "rose4", "rose5", "rose6", "rose7", "rose9"]
CROSSBAR = (42, 57)  # rows of the window's middle crossbar
WINDOW_BOTTOM = 126  # first row below the window's bottom rail
SHELF_TOP = 258  # first row of the shelf surface under the jar
# The jar's floor (the moss, hills, rocks, paths and soil) comes from a
# second painting (`FLOOR`), a repaint of the first with the back hills
# lower and the center hill's top broader, so plants have room under the
# window and a clear bed. It's scaled by 1 / FLOOR_SCALE and placed at
# FLOOR_OFFSET (source pixels) to line up with the first (fitted on the
# soil, pebbles and window, which both share), and replaces the art from
# FLOOR_TOP down, inside the glass and FLOOR_INSET pixels clear of its
# outline (`with_floor`). The palette still comes from the first painting
# alone, so no color moves.
FLOOR_SCALE = 0.882
FLOOR_OFFSET = (-82, -107)
FLOOR_TOP = WINDOW_BOTTOM
FLOOR_INSET = 2


def coarse(values):
    """Fine-pixel [values] (a number or a tuple of them, nested) in coarse
    pixels, for the coarse pass."""
    if isinstance(values, tuple):
        return tuple(coarse(v) for v in values)
    return values // COARSE


def fine(img: np.ndarray) -> np.ndarray:
    """A coarse image at fine pixels: each pixel doubled each way."""
    return np.repeat(np.repeat(img, COARSE, 0), COARSE, 1)


def snap_cell(src: np.ndarray, i: int, j: int, dx: float = 0, dy: float = 0, d: int = 1) -> np.ndarray:
    """Native pixel (i, j): the median of the middle of its cell, the cell
    moved (dx, dy) source pixels, on a grid of [d] pixels per art pixel."""
    px, py = src.shape[1] / (GRID_W * d), src.shape[0] / (GRID_H * d)
    y0, y1 = int(j * py + dy + 0.2 * py), int(np.ceil((j + 1) * py + dy - 0.2 * py))
    x0, x1 = int(i * px + dx + 0.2 * px), int(np.ceil((i + 1) * px + dx - 0.2 * px))
    return np.median(src[y0:y1, x0:x1].reshape(-1, 3), axis=0)


def snap(src: np.ndarray, d: int = 1, top: int = 0) -> np.ndarray:
    """[src] on its grid of [d] pixels per art pixel, from row [top] of it
    down (the rows above are left black)."""
    out = np.zeros((GRID_H * d, GRID_W * d, 3))
    for j in range(top, GRID_H * d):
        for i in range(GRID_W * d):
            out[j, i] = snap_cell(src, i, j, d=d)
    return out


def floor_source(size: tuple[int, int]) -> np.ndarray:
    """The floor painting scaled and placed over a source of [size] (w, h)."""
    floor = Image.open(FLOOR).convert("RGB")
    floor = floor.resize(
        (round(floor.width / FLOOR_SCALE), round(floor.height / FLOOR_SCALE)), Image.LANCZOS
    )
    canvas = Image.new("RGB", size)
    canvas.paste(floor, FLOOR_OFFSET)
    return np.asarray(canvas).astype(float)


def floor_mask(d: int = 1) -> np.ndarray:
    """Where the floor painting shows, at [d] pixels per art pixel: from
    FLOOR_TOP down, inside the glass and FLOOR_INSET art pixels clear of
    its outline."""
    mask = np.zeros((GRID_H * d, GRID_W * d), bool)
    for y in range(FLOOR_TOP * d, GRID_H * d):
        for x in range(GRID_W * d):
            cx, cy = (x + 0.5) / d, (y + 0.5) / d
            mask[y, x] = all(
                inside_glass(cx + dx * FLOOR_INSET, cy + dy * FLOOR_INSET)
                for dx, dy in ((0, 0), (1, 0), (-1, 0), (0, 1), (0, -1))
            )
    return mask


def with_floor(art: np.ndarray, floor: np.ndarray) -> np.ndarray:
    """[art] with the snapped [floor] where it shows (`floor_mask`)."""
    out = art.copy()
    mask = floor_mask()
    out[mask] = floor[mask]
    return out


def fine_floor(src: np.ndarray, art: np.ndarray, named, palette: np.ndarray) -> np.ndarray:
    """[art] (RGBA, coarse pixels) at fine pixels: its floor snapped from the floor
    painting at the fine grid and redrawn (`floor_polish.polish`, from the
    occluders in `terrarium_map.dart`), everything else doubled."""
    d = COARSE
    out = fine(art)
    mask = floor_mask(d)
    floor = lock(snap(floor_source((src.shape[1], src.shape[0])), d, FLOOR_TOP * d), palette)
    rgb = out[..., :3].copy()
    rgb[mask] = floor[mask]
    # The occluders and the ground band are in fine pixels already.
    occluders = build_lighting.occluders()
    rgb = floor_polish.polish(rgb, mask, named, occluders, FLOOR_TOP * d, build_lighting.GROUND_BOTTOM)
    out[..., :3] = np.where(mask[..., None], rgb, out[..., :3])
    return out


def resnap_town(src: np.ndarray, raw: np.ndarray) -> np.ndarray:
    """The lower panes snapped again at TOWN_GRID_OFFSET (in the art before
    the window moves). Each pane's last column is left as it was: moved half
    a cell right, it would reach into the frame."""
    out = raw.copy()
    dx, dy = TOWN_GRID_OFFSET
    for left, right in LOWER_PANES:
        for j in range(*LOWER_PANE_ROWS):
            for i in range(left + WINDOW_SHIFT, right + WINDOW_SHIFT - 1):
                out[j, i] = snap_cell(src, i, j, dx, dy)
    return out


def darken_town(art: np.ndarray, colors: dict[str, tuple[int, int, int]]) -> np.ndarray:
    """Steps the town's dark colors down in the lower panes' town rows, after
    the window moves: TOWN_DARKEN everywhere there, and TOWN_OUTLINE's
    color to its outline color along the tops of dark shapes."""
    out = art.copy()
    swap = {tuple(colors[a]): colors[b] for a, b in TOWN_DARKEN.items()}
    edge, ink = tuple(colors[TOWN_OUTLINE[0]]), colors[TOWN_OUTLINE[1]]
    dark = {edge, *swap}

    def at(x: int, y: int) -> tuple[int, ...]:
        return tuple(int(v) for v in art[y, x])

    for left, right in LOWER_PANES:
        for y in range(*TOWN_ROWS):
            for x in range(left, right):
                c = at(x, y)
                if c == edge and at(x, y - 1) not in dark:
                    out[y, x] = ink
                elif c in swap:
                    out[y, x] = swap[c]
    return out


def family(rgb: np.ndarray) -> str:
    h, l, s = colorsys.rgb_to_hls(*(rgb / 255))
    h *= 360
    if 35 <= h <= 65:
        return "moss"
    if 255 <= h <= 315:
        return "dusk"
    if h > 315 or (h < 10 and l >= 0.6):
        return "rose"
    if l >= 0.6:
        return "glow"
    if s < 0.4 and l >= 0.45:
        return "stone"
    return "wood"


FAMILY_ORDER = ["wood", "stone", "moss", "glow", "rose", "dusk", "cream", "ink", "blush", "coral", "shell", "chitin"]


def luminance(rgb) -> float:
    r, g, b = (np.asarray(rgb, float) / 255).tolist()
    return 0.2126 * r + 0.7152 * g + 0.0722 * b


def build_palette(pixels: np.ndarray) -> list[tuple[str, tuple[int, int, int]]]:
    cent, _ = kmeans2(pixels.reshape(-1, 3), PALETTE_SIZE, minit="++", iter=50, seed=SEED)
    colors = np.unique(cent.clip(0, 255).round().astype(int), axis=0)
    by_family: dict[str, list] = {f: [] for f in FAMILY_ORDER}
    for c in colors:
        by_family[family(c)].append(tuple(int(v) for v in c))
    by_family["cream"] = list(CREAM)
    by_family["ink"] = list(INK)
    by_family["blush"] = list(BLUSH)
    by_family["coral"] = list(CORAL)
    by_family["shell"] = list(SHELL)
    by_family["chitin"] = list(CHITIN)
    named = []
    for f in FAMILY_ORDER:
        for i, c in enumerate(sorted(by_family[f], key=luminance)):
            named.append((f"{f}{i}", c))
    return named


def lock(img: np.ndarray, palette: np.ndarray) -> np.ndarray:
    flat = img.reshape(-1, 3).astype(float)
    d = ((flat[:, None, :] - palette[None, :, :].astype(float)) ** 2).sum(-1)
    return palette[d.argmin(1)].reshape(img.shape).astype(np.uint8)


def draw_room(art: np.ndarray, colors: dict[str, tuple[int, int, int]]) -> np.ndarray:
    """Wall planks, the window's top rail and the shelf, around the art, in
    coarse pixels."""
    rng = np.random.default_rng(SEED)
    wood = [colors[k] for k in sorted((k for k in colors if k.startswith("wood")), key=lambda k: int(k[4:]))]
    # Darkest to lightest browns the wall uses (the art's own wall tones).
    ramp = [c for c in wood if 0.08 < luminance(c) < 0.3][:6]
    seam = wood[0] if luminance(wood[0]) < luminance(ramp[0]) else ramp[0]
    room_w, room_h, art_x, art_y = coarse((ROOM_W, ROOM_H, ART_X, ART_Y))
    room = np.zeros((room_h, room_w, 3), np.uint8)

    # Vertical planks with long grain runs and staggered butt joints.
    x = 0
    while x < room_w:
        width = int(rng.integers(9, 14))
        base = int(rng.integers(1, len(ramp) - 2))
        joints = set()
        y = int(rng.integers(0, 80))
        while y < room_h:
            joints.add(y)
            y += int(rng.integers(70, 130))
        for cx in range(x, min(x + width, room_w)):
            if cx == x:
                room[:, cx] = seam
                continue
            y = 0
            while y < room_h:
                run = int(rng.integers(6, 32))
                tone = base + int(rng.choice([-1, 0, 0, 0, 1]))
                if cx == x + 1:
                    tone = base + 1  # catch light on the plank's left edge
                room[y : y + run, cx] = ramp[max(0, min(len(ramp) - 1, tone))]
                y += run
        for jy in joints:
            room[jy, x : x + width] = seam
        x += width

    # The window's top rail: the crossbar's rows, set right above the art.
    bar = art[CROSSBAR[0] : CROSSBAR[1], WINDOW_LEFT:WINDOW_RIGHT]
    bar_h = bar.shape[0]
    room[art_y - bar_h : art_y, art_x + WINDOW_LEFT : art_x + WINDOW_RIGHT] = bar

    # The shelf: the art's surface rows carried out to the sides, a lit lip,
    # a front face and its shadow.
    surface = art[SHELF_TOP:GRID_H]
    top = art_y + SHELF_TOP
    for cx in range(room_w):
        src_x = cx - art_x
        if 0 <= src_x < GRID_W:
            continue
        # Mirror the art's outermost surface columns outward.
        m = min(-src_x - 1, GRID_W - 1) if src_x < 0 else max(2 * GRID_W - src_x - 1, 0)
        room[top : top + surface.shape[0], cx] = surface[:, m]
    lip = art_y + GRID_H
    lit = [c for c in wood if 0.2 < luminance(c) < 0.32]
    face = ramp[min(3, len(ramp) - 1)]
    room[lip, :] = lit[-1] if lit else ramp[-1]
    room[lip + 1 : lip + 12, :] = face
    for y in range(lip + 1, lip + 12):  # long horizontal grain on the face
        x = 0
        while x < room_w:
            run = int(rng.integers(10, 50))
            tone = 3 + int(rng.choice([-1, 0, 0, 1]))
            room[y, x : x + run] = ramp[max(0, min(len(ramp) - 1, tone))]
            x += run
    room[lip + 12, :] = seam
    room[lip + 13 : lip + 15, :] = ramp[0]
    return room


def inside_glass(x: float, y: float) -> bool:
    """Whether a pixel center is inside the jar's glass. Keep in step with
    `TerrariumArt.glass`."""
    left, top, right, bottom = 1.5, -1.0, 174.5, 257.5
    corners = [  # (corner center x, y, radius x, y, which side)
        (left + 18, top + 31, 18, 31, x < left + 18 and y < top + 31),
        (right - 19, top + 31, 19, 31, x > right - 19 and y < top + 31),
        (left + 26, bottom - 21, 26, 21, x < left + 26 and y > bottom - 21),
        (right - 26, bottom - 21, 26, 21, x > right - 26 and y > bottom - 21),
    ]
    if not (left <= x <= right and top <= y <= bottom):
        return False
    for cx, cy, rx, ry, here in corners:
        if here:
            return ((x - cx) / rx) ** 2 + ((y - cy) / ry) ** 2 <= 1
    return True


def center_window(art: np.ndarray) -> np.ndarray:
    """Moves the window (everything above WINDOW_BOTTOM but the glass's own
    outline) left by WINDOW_SHIFT, so it's centered over the jar like the jar
    is on screen. The strip it leaves on the right gets the left wall's
    columns, mirrored."""
    glass_colors = {tuple(int(v) for v in c) for c in GLASS_OUTLINE}

    def outline(x: int, y: int) -> bool:
        """One of the glass outline's pixels: its colors, near its edge."""
        if tuple(int(v) for v in art[y, x]) not in glass_colors:
            return False
        cx, cy = x + 0.5, y + 0.5
        here = inside_glass(cx, cy)
        return any(
            inside_glass(cx + dx * r, cy + dy * r) != here
            for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1), (1, 1), (1, -1), (-1, 1), (-1, -1))
            for r in range(1, GLASS_EDGE + 1)
        )

    out = art.copy()
    for y in range(WINDOW_BOTTOM):
        for x in range(WINDOW_LEFT, GRID_W):
            if outline(x, y):
                continue
            if x < WINDOW_RIGHT:
                src, step = x + WINDOW_SHIFT, -1
            else:
                src, step = GRID_W - 1 - x, 1  # the left wall, mirrored
            while outline(src, y):
                src += step
            out[y, x] = art[y, src]
    return out


def draw_steeple(art: np.ndarray, colors: dict[str, tuple[int, int, int]]) -> np.ndarray:
    """Draws the town's church steeple (STEEPLE) over the snapped art."""
    out = art.copy()
    x0, y0 = STEEPLE_AT
    for dy, row in enumerate(STEEPLE):
        for dx, key in enumerate(row):
            if key == "s":
                out[y0 + dy, x0 + dx] = art[y0 + dy, x0 - 1]
            elif key != ".":
                out[y0 + dy, x0 + dx] = colors[STEEPLE_COLORS[key]]
    return out


def find_clouds(art: np.ndarray, colors: dict[str, tuple[int, int, int]]) -> tuple[np.ndarray, np.ndarray]:
    """(cloud, sky): masks of the cloud pixels and of every pixel of the
    sky the clouds may drift over, in CLOUD_BANDS. The sky is any pixel
    of a band's panes in SKY_RAMP or CLOUD_ONLY (not the frame, the glass
    outline or the steeple); in each pane's row its own colors are the
    darkest of SKY_RAMP filling SKY_SHARE of the row and the next one if
    it does too (the gradient's dither), and the rest are cloud."""
    by_color = {tuple(c): n for n, c in colors.items()}
    names = np.array([[by_color.get(tuple(int(v) for v in p), "") for p in row] for row in art])
    cloudy = set(SKY_RAMP) | set(CLOUD_ONLY)
    cloud = np.zeros(art.shape[:2], bool)
    sky = np.zeros(art.shape[:2], bool)
    for panes, rows in CLOUD_BANDS:
        top, bottom = coarse(rows)
        for p in panes:
            left, _, right, _ = coarse(PANES[p])
            for y in range(top, bottom):
                row = names[y, left:right]
                count = {n: int((row == n).sum()) for n in SKY_RAMP}
                enough = [i for i, n in enumerate(SKY_RAMP) if count[n] >= SKY_SHARE * len(row)]
                own = {SKY_RAMP[enough[0]]}
                if enough[0] + 1 in enough:
                    own.add(SKY_RAMP[enough[0] + 1])
                for x in range(left, right):
                    if names[y, x] in cloudy:
                        sky[y, x] = True
                        cloud[y, x] = names[y, x] not in own
    return cloud, sky


def taper_clouds(cloud: np.ndarray) -> np.ndarray:
    """The clouds that reach a pane's side, narrowed to a wisp over its
    last CLOUD_TAPER columns: each column of a cloud keeps only the middle
    of its height, a share that shrinks to nothing at the side."""
    out = cloud.copy()
    labels, count = ndimage.label(cloud, structure=np.ones((3, 3)))
    for panes, rows in CLOUD_BANDS:
        top, bottom = coarse(rows)
        for p in panes:
            left, _, right, _ = coarse(PANES[p])
            for k in range(1, count + 1):
                blob = labels[top:bottom, left:right] == k
                for side in (0, -1):
                    if not blob[:, side].any():
                        continue
                    for d in range(CLOUD_TAPER):
                        x = d if side == 0 else blob.shape[1] - 1 - d
                        ys = np.nonzero(blob[:, x])[0]
                        if len(ys) == 0:
                            continue
                        mid, half = (ys.min() + ys.max()) / 2, (ys.max() - ys.min() + 1) / 2
                        for y in ys:
                            if abs(y - mid) + 0.5 > half * d / CLOUD_TAPER + 0.01:
                                out[top + y, left + x] = False
    return out


def split_clouds(
    art: np.ndarray, colors: dict[str, tuple[int, int, int]]
) -> tuple[np.ndarray, np.ndarray, np.ndarray]:
    """(art, clouds, sky): the art with its clouds taken out of the sky,
    each filled with the nearest of its row's own sky pixels in its pane;
    the clouds (tapered at the panes' sides, `taper_clouds`) as RGBA, clear
    elsewhere; and the sky they may drift over, white with alpha."""
    cloud, sky = find_clouds(art, colors)
    kept = taper_clouds(cloud)
    out = art.copy()
    for panes, rows in CLOUD_BANDS:
        top, bottom = coarse(rows)
        for p in panes:
            left, _, right, _ = coarse(PANES[p])
            for y in range(top, bottom):
                clear = [x for x in range(left, right) if sky[y, x] and not cloud[y, x]]
                for x in range(left, right):
                    if cloud[y, x]:
                        out[y, x] = art[y, min(clear, key=lambda c: (abs(c - x), c))]
    clouds = np.zeros((*art.shape[:2], 4), np.uint8)
    clouds[kept, :3] = art[kept]
    clouds[kept, 3] = 255
    mask = np.zeros((*art.shape[:2], 4), np.uint8)
    mask[sky] = 255
    return out, clouds, mask


def cut_haze(art: np.ndarray, colors: dict[str, tuple[int, int, int]]) -> np.ndarray:
    """The far hills' ridge and the sky above them in the lower panes'
    HAZE_ROWS, as RGBA, clear elsewhere: only HAZE_COLORS, so the town's
    roofs stay out, and nothing of the steeple (its window is the sky's
    glow)."""
    keep = {tuple(colors[n]) for n in HAZE_COLORS}
    sx, sy = STEEPLE_AT
    sw, sh = len(STEEPLE[0]), len(STEEPLE)
    out = np.zeros((*art.shape[:2], 4), np.uint8)
    for p in (2, 3):
        left, _, right, _ = coarse(PANES[p])
        for y in range(*coarse(HAZE_ROWS)):
            for x in range(left, right):
                if sx - 1 <= x <= sx + sw and sy - 1 <= y <= sy + sh:
                    continue
                if tuple(int(v) for v in art[y, x]) in keep:
                    out[y, x, :3] = art[y, x]
                    out[y, x, 3] = 255
    return out


def cut_outside(art: np.ndarray) -> np.ndarray:
    """RGBA art, clear outside the glass, so the room's wall shows there.
    The window frame and the shelf under the jar stay."""
    alpha = np.full(art.shape[:2], 255, np.uint8)
    for y in range(GRID_H):
        for x in range(GRID_W):
            in_window = WINDOW_LEFT <= x < WINDOW_RIGHT and y < WINDOW_BOTTOM
            if y < SHELF_TOP - 4 and not in_window and not inside_glass(x + 0.5, y + 0.5):
                alpha[y, x] = 0
    return np.dstack([art, alpha])


def write_palette(named) -> None:
    OUT_JSON.parent.mkdir(parents=True, exist_ok=True)
    OUT_JSON.write_text(
        json.dumps(
            {
                "source": str(SOURCE.relative_to(ROOT)),
                "colors": [{"name": n, "hex": "#%02x%02x%02x" % c} for n, c in named],
            },
            indent=2,
        )
        + "\n"
    )
    # Swatch: one row per family, 12 x 12 chips.
    rows = [[c for n, c in named if n.startswith(f)] for f in FAMILY_ORDER]
    cols = max(len(r) for r in rows)
    sw = np.zeros((len(rows) * 12, cols * 12, 3), np.uint8)
    for j, r in enumerate(rows):
        for i, c in enumerate(r):
            sw[j * 12 : j * 12 + 12, i * 12 : i * 12 + 12] = c
    Image.fromarray(sw).resize((sw.shape[1] * 4, sw.shape[0] * 4), Image.NEAREST).save(OUT_SWATCH)

    lines = [
        "// GENERATED by art/pipeline/build_background.py. Do not edit by hand.",
        "//",
        "// The game's palette, taken from the terrarium background, plus",
        "// cream, blush, coral, shell and chitin ramps for sprites. Plants, critters",
        "// and effects use",
        "// these colors (see art/pipeline/lock_palette.py to snap a sprite",
        "// to them).",
        "",
        "import 'dart:ui';",
        "",
        "abstract final class Palette {",
    ]
    for n, c in named:
        lines.append(f"  static const {n} = Color(0xFF{'%02X%02X%02X' % c});")
    lines.append("")
    lines.append("  /// Every color, in family order, darkest first within a family.")
    lines.append("  static const all = <Color>[")
    lines += [f"    {n}," for n, _ in named]
    lines.append("  ];")
    lines.append("")
    lines.append("  /// Each family's ramp, darkest first.")
    lines.append("  static const ramps = <String, List<Color>>{")
    for f in FAMILY_ORDER:
        members = [n for n, _ in named if n.startswith(f)]
        lines.append(f"    '{f}': [")
        lines += [f"      {m}," for m in members]
        lines.append("    ],")
    lines.append("  };")
    lines.append("}")
    OUT_DART.parent.mkdir(parents=True, exist_ok=True)
    OUT_DART.write_text("\n".join(lines) + "\n")
    if shutil.which("dart"):
        subprocess.run(["dart", "format", str(OUT_DART)], check=True, capture_output=True)


def load_palette() -> np.ndarray:
    data = json.loads(OUT_JSON.read_text())
    return np.array([[int(c["hex"][i : i + 2], 16) for i in (1, 3, 5)] for c in data["colors"]])


def check() -> bool:
    palette = {tuple(c) for c in load_palette().tolist()}
    ok = True
    for path in (OUT_ART, OUT_ROOM, OUT_CLOUDS, OUT_HAZE):
        rgba = np.asarray(Image.open(path).convert("RGBA")).reshape(-1, 4)
        px = rgba[rgba[:, 3] > 0][:, :3]
        stray = {tuple(p) for p in np.unique(px, axis=0).tolist()} - palette
        if stray:
            ok = False
            print(f"{path.relative_to(ROOT)}: {len(stray)} colors not in the palette")
    for path, want in (
        (OUT_ART, (ART_W, ART_H)),
        (OUT_CLOUDS, (ART_W, ART_H)),
        (OUT_SKY, (ART_W, ART_H)),
        (OUT_HAZE, (ART_W, ART_H)),
        (OUT_ROOM, (ROOM_W, ROOM_H)),
    ):
        size = Image.open(path).size
        if size != want:
            ok = False
            print(f"{path.name} is {size}, expected {want}")
    print("palette check:", "ok" if ok else "FAILED")
    return ok


def main() -> None:
    if "--check" in sys.argv:
        sys.exit(0 if check() else 1)
    src = np.asarray(Image.open(SOURCE).convert("RGB")).astype(float)
    raw = snap(src)
    named = build_palette(raw)
    raw = with_floor(raw, snap(floor_source((src.shape[1], src.shape[0]))))
    # The background is locked to its own colors only, never those added by
    # hand (the sprite ramps and the town's ink, placed by `darken_town`).
    palette = np.array([c for n, c in named if not n.startswith(EXTRA_FAMILIES)])
    town = resnap_town(src, raw)
    art = draw_steeple(darken_town(center_window(lock(town, palette)), dict(named)), dict(named))
    room = lock(draw_room(art, dict(named)), palette)
    art, clouds, sky = split_clouds(art, dict(named))
    OUT_ART.parent.mkdir(parents=True, exist_ok=True)
    full = cut_outside(art)
    full = fine_floor(src, full, named, palette)
    Image.fromarray(full).save(OUT_ART, optimize=True)
    Image.fromarray(fine(clouds)).save(OUT_CLOUDS, optimize=True)
    Image.fromarray(fine(sky)).save(OUT_SKY, optimize=True)
    Image.fromarray(fine(cut_haze(art, dict(named)))).save(OUT_HAZE, optimize=True)
    Image.fromarray(fine(room)).save(OUT_ROOM, optimize=True)
    write_palette(named)
    print(
        f"wrote {OUT_ART.name} {ART_W}x{ART_H}, {OUT_CLOUDS.name}, {OUT_SKY.name}, {OUT_HAZE.name}, "
        f"{OUT_ROOM.name} {ROOM_W}x{ROOM_H}, {len(named)} colors"
    )
    check()


if __name__ == "__main__":
    main()
