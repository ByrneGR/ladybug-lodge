"""The Ladybug Lodge: builds the game's background, a wooden planter of moss
in a Japanese room, its window above, from pieces made at the ladybug's
grain (`art/source/lodge/`, see its README), on the game's one pixel grid
(352 across).

- The moss field is the moss tile (`moss_tile.png`) laid across the
  planter's inside, with broad soft patches of light and shade stepped one
  color up or down its ramp (`PATCHES`), so the repeat doesn't show and the
  field has sunlit and shaded ground.
- The paths are drawn from data (`TRAILS`, the dirt the critters walk).
- The props (`PROPS`: the log, rocks, waterfall and sign) are sprites,
  placed by their top-left; each becomes an occluder, so critters walk
  behind it.
- The room, the window and the planter's wood are a stand-in for now: the
  blueprint (`planter_blueprint.webp`) scaled down, until their own pieces
  are made. So are the waterfall and the sign.

It writes `terrarium.png` (352 x 643), `room.png`, the clouds the game
drifts (`terrarium_clouds.png`, split from the window's sky) and the sky
they may cover (`terrarium_sky.png`), an empty haze cut, the palette (the
game's sprite colors first, unchanged, then the lodge's families), the
light ramps, the normal, occlusion and depth maps in `build_lighting.py`'s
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
import build_lighting as bl  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
SRC = ROOT / "art/source/lodge"
IMAGES = ROOT / "assets/images"
PALETTE_JSON = ROOT / "art/palette/palette.json"
PALETTE_PNG = ROOT / "art/palette/palette.png"
PALETTE_DART = ROOT / "lib/art/palette.dart"
MAP_DART = ROOT / "lib/world/lodge_map.dart"

W, H = 352, 643
# The room around the art (`TerrariumArt.roomSize`, `roomOrigin`).
ROOM_ORIGIN = (-40, -160)
ROOM_W, ROOM_H = 432, 960

# The sprite families every critter and plant is drawn in, kept first and
# unchanged so their palette indexes stay put.
SPRITE_FAMILIES = ("cream", "ink", "blush", "coral", "shell", "chitin")

# The planter's inside, where the moss grows: its back corners, then its
# front ones (wider, nearer the eye).
INSIDE = [(30, 172), (330, 172), (344, 571), (8, 571)]

# The window's panes (the view), behind the frame: keep in step with
# `TerrariumArt.windowPanes`.
PANES = [(47, 20, 87, 127), (94, 20, 173, 127), (180, 20, 260, 127), (267, 20, 302, 127)]
# The window's top strip of sky, above the transom (not a cloud band).
TOP_PANES = [(47, 0, 87, 12), (94, 0, 173, 12), (180, 0, 260, 12), (267, 0, 302, 12)]
# Rows of the panes the clouds drift in: keep in step with
# `TerrariumArt.cloudBands`.
CLOUD_ROWS = (20, 74)

# Broad light and shade over the moss: how big the patches are (a blur, in
# pixels) and the share of the field stepped lighter and darker.
PATCHES = {"size": 22.0, "light": 0.2, "shade": 0.22, "seed": 3}

# The dirt paths: polylines in art pixels (where they're drawn, and where
# critters walk along them), and their half width. A point given a name is
# a walk node (a rest stop); the points between are the edge's bends.
TRAIL_HALF = 5.0
TRAILS = {
    "logTrail": [
        ((106, 228), "logMouth"), (114, 222), (108, 230), (90, 238), ((74, 246), "logBend"),
        (62, 256), (46, 268), (36, 282), ((38, 300), "leftUpper"), (50, 316), ((58, 332), "leftStone"),
        (40, 346), (26, 360), ((30, 376), "leftBend"), (50, 386), (40, 398), ((34, 410), "leftLow"),
        (46, 422), (72, 434), ((106, 446), "middleWest"), (122, 458), (108, 472), ((92, 484), "frontLeft"),
        (84, 498), (92, 510), ((104, 518), "frontLeftEnd"),
    ],
    "pondTrail": [
        ((230, 248), "pond"), (238, 256), (228, 266), ((222, 276), "pondBend"), (236, 286), (258, 294),
        ((274, 306), "right"), (296, 318), ((318, 328), "rightEdge"), (338, 336),
    ],
    "frontTrail": [
        (340, 476), ((314, 486), "frontRight"), (288, 498), (262, 508), ((244, 520), "frontBend"),
        (230, 534), (222, 548), ((230, 566), "front"),
    ],
}

# Walk nodes out on the moss, between the plots: where critters wander and
# rest off the paths.
MEADOW = {
    "back": (180, 246),
    "backLeft": (128, 250),
    "middle": (180, 410),
    "middleEast": (266, 418),
    "middleBack": (180, 360),
    "east": (312, 380),
    "southEast": (300, 456),
    "south": (180, 510),
    "southWest": (136, 520),
}

# Where plants grow: a plot's id (saved with its plant, so never renamed),
# and its plant's foot. Each is a soil patch wide; the grid's columns are
# far enough apart that a critter eating from either side has room, and
# neighbors' eat spots are apart (two critters resting stay 14 apart).
PLOTS = [
    ("r1c1", (88, 284)), ("r1c2", (180, 284)),
    ("r2c1", (88, 334)), ("r2c2", (180, 334)), ("r2c3", (270, 344)),
    ("r3c1", (88, 384)), ("r3c2", (180, 384)), ("r3c3", (270, 394)),
    ("r4c2", (180, 434)), ("r4c3", (270, 444)),
    ("r5c2", (180, 484)),
    ("r6c2", (176, 534)),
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
    ("log", "log_snapped.png", "all", (14, 158)),
    ("waterfall", "blueprint", (196, 146, 336, 242), (196, 146)),
    ("sign", "blueprint", (278, 240, 342, 302), (278, 240)),
    ("rockBackLeft", "rocks_snapped.png", 3, (28, 222)),
    ("pebbleBackLeft", "rocks_snapped.png", 0, (52, 232)),
    ("rockLeft", "rocks_snapped.png", 2, (18, 326)),
    ("pebbleRight", "rocks_snapped.png", 1, (296, 488)),
    ("rockFrontRight", "rocks_snapped.png", 4, (292, 528)),
    ("boulderFrontLeft", "rocks_snapped.png", 5, (12, 520)),
]

# The lodge's own palette families, after the sprites'.
LODGE_FAMILIES = bl.SCENE_ONLY

# Where nothing may be placed by the map (the planter's rim and beyond).
NODE_MARGIN = 10


def inside(poly, x: float, y: float) -> bool:
    return bl.inside(poly, x, y)


def mask_of(poly) -> np.ndarray:
    m = np.zeros((H, W), bool)
    # Even-odd fill, a row at a time.
    for y in range(H):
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
    the planter's wood, the waterfall and the sign)."""
    im = Image.open(SRC / "planter_blueprint.webp").convert("RGB")
    return np.asarray(im.resize((W, H), Image.BOX)).astype(int)


def moss_tile() -> np.ndarray:
    return np.asarray(Image.open(SRC / "moss_tile.png").convert("RGB")).astype(int)


def recolor_moss(sprite: np.ndarray, moss: list[tuple[int, int, int]]) -> np.ndarray:
    """A prop's moss (its yellow-greens) in the moss tile's greens, matched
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
    return sorted(cs, key=luminance)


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
        "// shell, chitin, and the older background families the sprites",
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


def moss_field(inside_mask: np.ndarray, tile: np.ndarray, turf: list) -> np.ndarray:
    """The moss tile across the field, each pixel stepped a color lighter or
    darker on the turf ramp where a broad patch of light or shade lies."""
    th, tw = tile.shape[:2]
    ys, xs = np.mgrid[0:H, 0:W]
    field = tile[ys % th, xs % tw]
    index = {c: i for i, c in enumerate(turf)}
    idx = np.zeros((H, W), int)
    for y in range(H):
        for x in range(W):
            idx[y, x] = index.get(tuple(int(v) for v in field[y, x]), 0)
    rng = np.random.default_rng(PATCHES["seed"])
    noise = ndimage.gaussian_filter(rng.standard_normal((H, W)), PATCHES["size"], mode="wrap")
    noise /= noise.std()
    lo, hi = np.quantile(noise, [PATCHES["shade"], 1 - PATCHES["light"]])
    step = np.where(noise > hi, 1, np.where(noise < lo, -1, 0))
    # Only where it keeps a clump's shape: the light tops step up, the
    # hollows down, so the clumps still read.
    idx = np.clip(idx + step, 0, len(turf) - 1)
    pal = np.array(turf)
    return np.where(inside_mask[..., None], pal[idx], 0)


def trail_mask() -> tuple[np.ndarray, np.ndarray]:
    """The dirt, and how far in from its edge each dirt pixel is."""
    ys, xs = np.mgrid[0:H, 0:W] + 0.5
    dist = np.full((H, W), np.inf)
    for stops in TRAILS.values():
        pts = [s[0] if isinstance(s[0], tuple) else s for s in stops]
        for (ax, ay), (bx, by) in zip(pts, pts[1:]):
            vx, vy = bx - ax, by - ay
            t = np.clip(((xs - ax) * vx + (ys - ay) * vy) / (vx * vx + vy * vy), 0, 1)
            d = np.hypot(xs - (ax + t * vx), ys - (ay + t * vy))
            dist = np.minimum(dist, d)
    # A ragged edge: the moss's clumps push in and out a pixel or two.
    rng = np.random.default_rng(11)
    wobble = ndimage.gaussian_filter(rng.standard_normal((H, W)), 1.6) * 3.2
    edge = TRAIL_HALF + wobble
    dirt = dist < edge
    dirt = ndimage.binary_opening(dirt, iterations=1)
    depth_in = ndimage.distance_transform_edt(dirt)
    return dirt, depth_in


def draw_dirt(art: np.ndarray, dirt: np.ndarray, depth_in: np.ndarray, dirt_ramp: list, peb: list) -> np.ndarray:
    """The paths: packed earth, darker just under the moss that overhangs
    their back edge, with a few pale pebbles."""
    rng = np.random.default_rng(5)
    out = art.copy()
    base = np.array(dirt_ramp)
    # Shaded under the moss above: dirt whose pixel above is moss.
    moss_above = np.zeros_like(dirt)
    moss_above[1:] = ~dirt[:-1]
    moss_above2 = np.zeros_like(dirt)
    moss_above2[2:] = ~dirt[:-2]
    speck = rng.random((H, W))
    k = np.full((H, W), 2)
    k = np.where(speck < 0.08, 3, k)
    k = np.where(speck > 0.94, 1, k)
    k = np.where(moss_above2, 1, k)
    k = np.where(moss_above, 0, k)
    out[dirt] = base[k][dirt]
    # Pebbles: two-pixel pale stones with a dark pixel under them.
    for _ in range(140):
        y, x = rng.integers(0, H - 2), rng.integers(0, W - 2)
        if dirt[y, x] and dirt[y, x + 1] and dirt[y + 1, x] and depth_in[y, x] >= 2:
            out[y, x] = peb[1]
            out[y, x + 1] = peb[0] if rng.random() < 0.5 else peb[1]
            out[y + 1, x] = base[0]
            out[y + 1, x + 1] = base[0]
    return out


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
        "/// The Ladybug Lodge's layout: walk paths along the dirt and across",
        "/// the moss, each plot's eat spots, the plots, and the props (the log,",
        "/// rocks, waterfall and sign) as occluders, so critters walk behind",
        "/// them. A flat floor: no hilltops.",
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
        lines.append(f"    Plot('{pid}', foot: {off(foot)}, hill: null, maxHeight: {PLOT_MAX_HEIGHT}),")
    lines += ["  ],", "  occluders: ["]
    for oid, poly, base in occ:
        lines.append(f"    Occluder('{oid}', [{', '.join(off(p) for p in poly)}], baseY: {base:g}),")
    lines += ["  ],", ");"]
    MAP_DART.write_text("\n".join(lines) + "\n")
    if shutil.which("dart"):
        subprocess.run(["dart", "format", str(MAP_DART)], check=True, capture_output=True)


# --- light maps ------------------------------------------------------------------

# How far the floor tips up toward the back (as `build_lighting.GROUND_TILT`).
FLOOR_TILT = 0.55
# How much the art's own light and dark bumps each surface.
DETAIL = {"turf": 1.3, "dirt": 0.5, "prop": 0.6, "room": 0.3}
RESPONSE = {"turf": 1.0, "dirt": 1.0, "prop": 1.0, "room": 0.45}
PROP_REACH, PROP_HEIGHT = 9.0, 9.0
# Depth for the haze: the rows at which the floor is at the front (none)
# and at the back (full). Keep in step with `SceneLight.depthFront` and
# `depthBack`. The planter is close: far beyond its back, so its back row
# gets only a little haze.
DEPTH_FRONT, DEPTH_BACK = 575.0, -700.0
# Contact shadows (light-ramp steps): the planter's walls on the moss
# along them, each prop on the ground round its foot, and the moss's lip
# over the dirt's back edge.
WALL_REACH, WALL_STEPS = (7.0, 0.0, 7.0), 1.6
PROP_AO_REACH, PROP_AO_STEPS = (5.0, 4.0, 7.0), 1.8


def light_maps(art: np.ndarray, kinds: np.ndarray, prop_masks, inside_mask, dirt, occ):
    rgb = art[..., :3].astype(float)
    lum = (0.2126 * rgb[..., 0] + 0.7152 * rgb[..., 1] + 0.0722 * rgb[..., 2]) / 255
    height = np.zeros((H, W))
    for m in prop_masks:
        height = np.where(m, np.maximum(height, bl.mound(m, PROP_REACH, PROP_HEIGHT)), height)
    gain = np.vectorize(DETAIL.get)(kinds).astype(float)
    detail = lum - ndimage.uniform_filter(lum, 3)
    height = ndimage.gaussian_filter(height, 1.2) + detail * gain * 12
    gy, gx = np.gradient(height)
    n = np.dstack([-gx, -gy, np.ones_like(height)])
    n /= np.linalg.norm(n, axis=2, keepdims=True)
    tilt = np.where((kinds == "turf") | (kinds == "dirt"), FLOOR_TILT, 0.0)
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
        k = bl._kernel(*reach)
        r = k.shape[0] // 2
        full = np.zeros_like(k, bool)
        full[:r] = side == "above"
        full[r + 1 :] = side == "below"
        c = np.clip(bl._cover(mask, k, full), 0, 1)
        return np.where(receivers, steps * c, 0)

    walls = ~inside_mask
    walls[INSIDE[2][1] :] = False  # the front board is below the moss, not over it
    out = shade(floor, walls, WALL_REACH, WALL_STEPS)
    out = np.maximum(out, shade(floor, any_prop, PROP_AO_REACH, PROP_AO_STEPS))
    lip = np.zeros_like(dirt)
    lip[1:] = dirt[1:] & ~dirt[:-1]
    out = np.maximum(out, np.where(lip, 0.8, 0))
    shade_steps = np.clip(out, 0, bl.SHADE_MAX)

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
# head rail becomes the wall above it (`HEAD_ROW`), and below the window's
# sill a patch of the tatami tiles out to each side (`FLOOR_PATCH`), and the
# tatami's last rows repeat down (`TATAMI`).
SHOJI = ((0, 40), (W - 40, W))
WALL_BOTTOM = 160
HEAD_ROW = 128
SHOJI_ROWS = (24, 72)
FLOOR_PATCH = (120, 184)
TATAMI = (H - 31, H)


def room_around(art: np.ndarray) -> np.ndarray:
    out = np.zeros((ROOM_H, ROOM_W, 4), np.uint8)
    ox, oy = -ROOM_ORIGIN[0], -ROOM_ORIGIN[1]
    for y in range(ROOM_H):
        ay = y - oy
        for x in range(ROOM_W):
            ax = x - ox
            if 0 <= ax < W and 0 <= ay < H:
                out[y, x] = art[ay, ax]
                continue
            sy = ay
            if ay < 0:
                sy = SHOJI_ROWS[0] + (ay % (SHOJI_ROWS[1] - SHOJI_ROWS[0]))
            elif ay >= H:
                sy = TATAMI[0] + (ay - H) % (TATAMI[1] - TATAMI[0])
            if 0 <= ax < W:
                sx = ax
                if ay < 0 and SHOJI[0][1] <= ax < SHOJI[1][0]:
                    sy = HEAD_ROW
            elif sy < WALL_BOTTOM:
                (l, r) = SHOJI[0] if ax < 0 else SHOJI[1]
                sx = l + (ax - l) % (r - l)
            else:
                # The floor: a patch of the tatami below the planter, tiled.
                l, r = FLOOR_PATCH
                sx = l + ax % (r - l)
                sy = TATAMI[0] + (ay - WALL_BOTTOM) % (TATAMI[1] - TATAMI[0])
            out[y, x] = art[sy, sx]
    return out


# --- main ----------------------------------------------------------------------------


def main() -> None:
    bp = blueprint()
    inside_mask = mask_of(INSIDE)
    tile = moss_tile()

    # Palette: the sprite families as they were, then the lodge's.
    # (Leaving out the lodge's own, from the last run.)
    old = old_palette()
    keep = [(n, c) for n, c in old if family(n) not in LODGE_FAMILIES]
    old_families = list(dict.fromkeys(family(n) for n, _ in keep))
    tile_colors = sorted({tuple(int(v) for v in c) for c in tile.reshape(-1, 3)}, key=luminance)
    turf = headroom(tile_colors, up=2, down=1)
    the_props = props(bp, tile_colors)
    rock_px = np.concatenate([p[1][p[1][..., 3] > 0][:, :3] for p in the_props if p[0].startswith(("rock", "pebble", "boulder"))])
    bark_px = np.concatenate([p[1][p[1][..., 3] > 0][:, :3] for p in the_props if p[0] == "log"])
    is_turf = lambda px: np.array([tuple(int(v) for v in c) in set(turf) for c in px])  # noqa: E731
    rock = ramp_of(rock_px[~is_turf(rock_px)], 10)
    bark = ramp_of(bark_px[~is_turf(bark_px)], 14)
    # Dirt: the blueprint's paths' colors (light browns).
    r, g, b = bp[..., 0], bp[..., 1], bp[..., 2]
    path_px = bp[(r > g + 15) & (g > b + 15) & (r > 150) & inside_mask]
    dirt_ramp = ramp_of(path_px, 4, seed=2)
    pebbles = ramp_of(bp[(np.abs(r - g) < 12) & (np.abs(g - b) < 18) & (r > 160) & inside_mask], 2, seed=2)
    # The stand-in room, window, waterfall and sign: the blueprint's colors.
    stand = ~inside_mask.copy()
    for pid, img, (x0, y0), is_stand in the_props:
        if is_stand:
            h, w = img.shape[:2]
            stand[y0 : y0 + h, x0 : x0 + w] |= img[..., 3] > 0
    room = ramp_of(bp[stand], 56, seed=4)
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

    # The art: the stand-in room, the moss field, the dirt, then the props
    # back to front.
    room_pal = np.array(room)
    art = np.zeros((H, W, 4), np.uint8)
    art[..., :3] = lock(bp, room_pal)
    art[..., 3] = 255
    art[..., :3] = np.where(inside_mask[..., None], moss_field(inside_mask, tile, turf), art[..., :3])
    dirt, depth_in = trail_mask()
    dirt &= inside_mask
    art[..., :3] = draw_dirt(art[..., :3], dirt, depth_in, dirt_ramp, pebbles)
    kinds = np.full((H, W), "room", object)
    kinds[inside_mask] = "turf"
    kinds[dirt] = "dirt"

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

    # Clouds off the sky.
    art_rgb, clouds, sky = split_clouds(art, set())
    art[..., :3] = art_rgb[..., :3]
    clouds[..., :3] = np.where(clouds[..., 3:] > 0, lock(clouds, all_colors), 0)

    nodes, edges = build_map(occ, inside_mask)
    write_map(nodes, edges, occ)

    room_img = room_around(art)

    n, response, shade, far = light_maps(art, kinds, prop_masks, inside_mask, dirt, occ)
    IMAGES.mkdir(parents=True, exist_ok=True)
    Image.fromarray(art).save(IMAGES / "terrarium.png", optimize=True)
    Image.fromarray(room_img).save(IMAGES / "room.png", optimize=True)
    Image.fromarray(clouds).save(IMAGES / "terrarium_clouds.png", optimize=True)
    Image.fromarray(sky).save(IMAGES / "terrarium_sky.png", optimize=True)
    Image.fromarray(np.zeros((H, W, 4), np.uint8)).save(IMAGES / "terrarium_haze.png", optimize=True)
    bl.encode(n, response).save(IMAGES / "terrarium_normal.png", optimize=True)
    bl.encode_occlusion(shade).save(IMAGES / "terrarium_occlusion.png", optimize=True)
    bl.encode_gray(far).save(IMAGES / "terrarium_depth.png", optimize=True)
    ramps = bl.light_ramps().astype(np.uint8)
    Image.fromarray(np.dstack([ramps, np.full(ramps.shape[:2], 255, np.uint8)])).save(
        IMAGES / "light_ramps.png", optimize=True
    )
    print(f"wrote the lodge: {W}x{H}, {len(named)} colors, {len(nodes)} nodes, {len(edges)} edges, {len(occ)} props")

    if "--preview" in sys.argv:
        out_dir = Path(sys.argv[sys.argv.index("--preview") + 1])
        out_dir.mkdir(parents=True, exist_ok=True)
        from light_model import light

        a = art.astype(float) / 255
        lit = light(a, n, response, bl.light_ramps() / 255, shade, far)
        for name, img in (("painted", a), ("lit", lit)):
            im = Image.fromarray((np.clip(img, 0, 1) * 255).astype(np.uint8))
            im.resize((W * 3, H * 3), Image.NEAREST).save(out_dir / f"{name}.png")
        print(f"previews in {out_dir}")


if __name__ == "__main__":
    main()
