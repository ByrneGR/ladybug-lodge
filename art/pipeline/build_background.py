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
   snap, is drawn by hand (`draw_steeple`).
4. Write the palette as JSON, a swatch PNG and `lib/art/palette.dart`.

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
from scipy.cluster.vq import kmeans2

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / "art/source/terrarium_sunset.webp"
OUT_ART = ROOT / "assets/images/terrarium.png"
OUT_ROOM = ROOT / "assets/images/room.png"
OUT_JSON = ROOT / "art/palette/palette.json"
OUT_SWATCH = ROOT / "art/palette/palette.png"
OUT_DART = ROOT / "lib/art/palette.dart"

# The art's true size. Keep in step with `TerrariumArt.size` in Dart.
ART_W, ART_H = 176, 264
# The room around it, and where the art sits in it. Keep in step with
# `TerrariumArt.roomSize` and `TerrariumArt.origin`.
ROOM_W, ROOM_H = 216, 480
ART_X, ART_Y = 20, 108
PALETTE_SIZE = 48
SEED = 7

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
    "d": "dusk0",  # the spire
    "L": "rose4",  # the ledge, catching the light
    "l": "rose2",  # the tower's lit side
    "r": "rose1",  # the tower
    "e": "dusk1",  # its shaded side
    "g": "glow3",  # the window
}
CROSSBAR = (42, 57)  # rows of the window's middle crossbar
WINDOW_BOTTOM = 126  # first row below the window's bottom rail
SHELF_TOP = 258  # first row of the shelf surface under the jar


def snap(src: np.ndarray) -> np.ndarray:
    px, py = src.shape[1] / ART_W, src.shape[0] / ART_H
    out = np.zeros((ART_H, ART_W, 3))
    for j in range(ART_H):
        y0, y1 = int(j * py + 0.2 * py), int(np.ceil((j + 1) * py - 0.2 * py))
        for i in range(ART_W):
            x0, x1 = int(i * px + 0.2 * px), int(np.ceil((i + 1) * px - 0.2 * px))
            out[j, i] = np.median(src[y0:y1, x0:x1].reshape(-1, 3), axis=0)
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


FAMILY_ORDER = ["wood", "stone", "moss", "glow", "rose", "dusk"]


def luminance(rgb) -> float:
    r, g, b = (np.asarray(rgb, float) / 255).tolist()
    return 0.2126 * r + 0.7152 * g + 0.0722 * b


def build_palette(pixels: np.ndarray) -> list[tuple[str, tuple[int, int, int]]]:
    cent, _ = kmeans2(pixels.reshape(-1, 3), PALETTE_SIZE, minit="++", iter=50, seed=SEED)
    colors = np.unique(cent.clip(0, 255).round().astype(int), axis=0)
    by_family: dict[str, list] = {f: [] for f in FAMILY_ORDER}
    for c in colors:
        by_family[family(c)].append(tuple(int(v) for v in c))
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
    """Wall planks, the window's top rail and the shelf, around the art."""
    rng = np.random.default_rng(SEED)
    wood = [colors[k] for k in sorted((k for k in colors if k.startswith("wood")), key=lambda k: int(k[4:]))]
    # Darkest to lightest browns the wall uses (the art's own wall tones).
    ramp = [c for c in wood if 0.08 < luminance(c) < 0.3][:6]
    seam = wood[0] if luminance(wood[0]) < luminance(ramp[0]) else ramp[0]
    room = np.zeros((ROOM_H, ROOM_W, 3), np.uint8)

    # Vertical planks with long grain runs and staggered butt joints.
    x = 0
    while x < ROOM_W:
        width = int(rng.integers(9, 14))
        base = int(rng.integers(1, len(ramp) - 2))
        joints = set()
        y = int(rng.integers(0, 80))
        while y < ROOM_H:
            joints.add(y)
            y += int(rng.integers(70, 130))
        for cx in range(x, min(x + width, ROOM_W)):
            if cx == x:
                room[:, cx] = seam
                continue
            y = 0
            while y < ROOM_H:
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
    room[ART_Y - bar_h : ART_Y, ART_X + WINDOW_LEFT : ART_X + WINDOW_RIGHT] = bar

    # The shelf: the art's surface rows carried out to the sides, a lit lip,
    # a front face and its shadow.
    surface = art[SHELF_TOP:ART_H]
    top = ART_Y + SHELF_TOP
    for cx in range(ROOM_W):
        src_x = cx - ART_X
        if 0 <= src_x < ART_W:
            continue
        # Mirror the art's outermost surface columns outward.
        m = min(-src_x - 1, ART_W - 1) if src_x < 0 else max(2 * ART_W - src_x - 1, 0)
        room[top : top + surface.shape[0], cx] = surface[:, m]
    lip = ART_Y + ART_H
    lit = [c for c in wood if 0.2 < luminance(c) < 0.32]
    face = ramp[min(3, len(ramp) - 1)]
    room[lip, :] = lit[-1] if lit else ramp[-1]
    room[lip + 1 : lip + 12, :] = face
    for y in range(lip + 1, lip + 12):  # long horizontal grain on the face
        x = 0
        while x < ROOM_W:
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
        for x in range(WINDOW_LEFT, ART_W):
            if outline(x, y):
                continue
            if x < WINDOW_RIGHT:
                src, step = x + WINDOW_SHIFT, -1
            else:
                src, step = ART_W - 1 - x, 1  # the left wall, mirrored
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


def cut_outside(art: np.ndarray) -> np.ndarray:
    """RGBA art, clear outside the glass, so the room's wall shows there.
    The window frame and the shelf under the jar stay."""
    alpha = np.full(art.shape[:2], 255, np.uint8)
    for y in range(ART_H):
        for x in range(ART_W):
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
        "// The game's palette, taken from the terrarium background. Plants,",
        "// critters and effects should use these colors (see",
        "// art/pipeline/lock_palette.py to snap a sprite to them).",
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
    for path in (OUT_ART, OUT_ROOM):
        rgba = np.asarray(Image.open(path).convert("RGBA")).reshape(-1, 4)
        px = rgba[rgba[:, 3] > 0][:, :3]
        stray = {tuple(p) for p in np.unique(px, axis=0).tolist()} - palette
        if stray:
            ok = False
            print(f"{path.relative_to(ROOT)}: {len(stray)} colors not in the palette")
    size = Image.open(OUT_ART).size
    if size != (ART_W, ART_H):
        ok = False
        print(f"terrarium.png is {size}, expected {(ART_W, ART_H)}")
    print("palette check:", "ok" if ok else "FAILED")
    return ok


def main() -> None:
    if "--check" in sys.argv:
        sys.exit(0 if check() else 1)
    src = np.asarray(Image.open(SOURCE).convert("RGB")).astype(float)
    raw = snap(src)
    named = build_palette(raw)
    palette = np.array([c for _, c in named])
    art = draw_steeple(center_window(lock(raw, palette)), dict(named))
    room = lock(draw_room(art, dict(named)), palette)
    OUT_ART.parent.mkdir(parents=True, exist_ok=True)
    Image.fromarray(cut_outside(art)).save(OUT_ART, optimize=True)
    Image.fromarray(room).save(OUT_ROOM, optimize=True)
    write_palette(named)
    print(f"wrote {OUT_ART.name} {ART_W}x{ART_H}, {OUT_ROOM.name} {ROOM_W}x{ROOM_H}, {len(named)} colors")
    check()


if __name__ == "__main__":
    main()
