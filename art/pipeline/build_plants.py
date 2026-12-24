"""Builds the plants' sprites and normal maps for the light shader.

    python art/pipeline/build_plants.py                    # write them all
    python art/pipeline/build_plants.py --preview <dir>    # also lit previews

For each plant stage in PLANTS, writes its source (already on the palette:
checked here), recolored by its TONES, to `assets/images/plants/<name>.png`
(the source in `art/source/` is never changed) and writes
`<name>_normal.png` beside it, in `lighting.py`'s format: the same size
as the sprite, fully opaque (Flutter premultiplies alpha), R and G the facing
(x right, y down, -1..1 mapped to 0..255), B how much the light changes it
(0 where the sprite is clear).

The shapes come from simple solids, not from the colors' light and dark.
How a kind's parts are read is its manifest's `shape`. A "toadstool" (the
default; the mushroom) is read by its palette families:
- rose is cap. Each cap is a dome: its top faces up, its sides face out and
  its lower rim faces the viewer;
- cream inside a cap (enclosed by its rose) is a spot on the dome;
- cream right under a cap (the pixel above it is cap) is gills, facing down
  and a little toward the viewer;
- the rest of the cream is stem: an upright cylinder, each row's width its
  own, so stems may flare;
- the darkest rose (OUTLINE) is the line art: each outline pixel takes the
  part it borders most closely, and responds a little less to the light, so
  the line stays a line.

"Foliage" (the fern, the fittonia) is one leafy clump: its fern or nerve
greens, the bark and dirt of the fern's dried fronds, and the fittonia's
pink veins (coral, rose, blush) are all frond, and the whole plant is one low,
broad dome over its leaves (FROND_ROUND, FROND_TOP), its top facing up; its
outline is `fern0` (`bark3` on a dried frond, `nerve0` on a fittonia), as above.

An overgrowth overlay (`<last>_over_<piece>_<k>`, `content.plant_looks`'
`under`) is read and lit as part of the grown plant under it, then cut back
to its own pixels, so its normals are the plant's dome's.

Each stage also gets:
- `<name>_occlusion.png`: contact shadows in `lighting.py`'s
  occlusion format (light-ramp steps darker, over SHADE_MAX): the top of
  each stem, under its cap's gills, and the foot of each stem, where it
  meets the ground (foliage: its base, round its foot, BASE_SHADE);
- `<name>_haze.png`: how much of the plant's haze each pixel takes (gray,
  1 for most). The outline takes OUTLINE_HAZE: the haze lifts dark colors
  most, and the line art should stay a line. The game scales it by the
  plant's haze depth to make its depth map.

And for every sprite, `assets/images/sprite_ramps.png`: the light ramps
(`lighting.light_ramps`) with steps up kept within each color's own
family, or the sprite-only ramp that's its highlights (HIGHLIGHTS: rose
steps up into blush, where the background's ramps would step it into
orange glow); with neither, the color holds. Steps down are the same.
Rerun this after `build_planter.py`.

The soil patch every planted plant stands in (PATCHES; `SoilPatch` in
`lib/world/plants.dart`) is drawn here from data, not painted: a low oval
mound of fresh turned earth in the browns of the jar's sunlit paths, a
little darker, so it reads as dug rather than as a hole: shaded in bands
by how much it faces the sun (SOIL_RAMP, SOIL_LIGHT), darker down its front,
outlined only along its lower edge, with a few clods and sparse grains. It gets the same four files as a plant stage: its normal map
faces up on top and toward the viewer down its front; its occlusion map is
empty (the game draws the plant's foot shadow into it) and its haze map is
full.

Rerun after drawing or changing a plant's source.
"""

from __future__ import annotations

import json
import re
import sys
from pathlib import Path

import numpy as np
from PIL import Image
from scipy import ndimage

sys.path.insert(0, str(Path(__file__).parent))
from content import manifests, plant_looks  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / "art/source"
OUT = ROOT / "assets/images/plants"
OUT_RAMPS = ROOT / "assets/images/sprite_ramps.png"
PALETTE = ROOT / "art/palette/palette.json"

# Every plant stage, from the plants' manifests (`assets/content/plants/`),
# then each kind's grown stage bitten (`content.plant_looks`): its source and
# the name it's written under.
PLANTS = {s["name"]: SOURCE / s["source"] for s in plant_looks()}

# Recolors applied as a stage's sprite is written (its parts are found
# from the source's colors first): the mushroom's cap a step darker than
# painted, into the sprite-only coral ramp, keeping its highlight, so the
# cap doesn't wash out under the frame's grade and its spots stand out.
# Each stage's `tones` in its manifest.
TONES = {s["name"]: s.get("tones", {}) for s in plant_looks()}
# How each stage's parts are read (its kind's `shape`), and its foot.
SHAPES = {s["name"]: s["shape"] for s in plant_looks()}
# An overgrowth overlay's plant under it: it's lit as part of it.
UNDER = {s["name"]: SOURCE / s["under"] for s in plant_looks() if "under" in s}
FEET = {s["name"]: s["foot"] for s in plant_looks()}

# Soil patches: the canvas (w, h) and the oval of earth on it (its middle
# and half its width and height, in canvas pixels). Keep in step with
# `SoilPatch` in `lib/world/plants.dart`. A plant's foot lands three rows
# down (`SoilPatch.foot`), so in the jar's 3/4 view most of the patch shows
# in front of the stems; a little wider than the mushroom's caps, so it
# shows at the sides too, and low enough that the hill still reads.
# From the patches' manifests (`assets/content/soil_patches/`).
PATCHES = {
    m["id"]: {
        "size": tuple(m["size"]),
        "middle": tuple(map(float, m["oval"]["middle"])),
        "half": tuple(map(float, m["oval"]["half"])),
    }
    for m in manifests("soil_patches")
}
# The patch's colors: fresh turned earth, a little darker and richer than
# the jar's sunlit paths (whose browns these are) so it reads as dug, never
# as a hole. Its mound is shaded by how much it faces the sun (SOIL_LIGHT,
# from the upper left), in SOIL_RAMP's bands, darkest first; its front rim
# is SOIL["front"] and only its lower edge is outlined (SOIL["edge"]): its
# back edge meets the moss (the game leaves some of its edge pixels out,
# as if the moss grew over them: `SoilDrape`).
SOIL_RAMP = ["wood4", "wood5", "wood7", "wood9"]
SOIL_LIGHT = (-0.2, -0.75, 0.6)
SOIL = {"front": "wood3", "edge": "wood1", "lump": "wood12", "pit": "wood3", "crumb": "wood12", "speck": "wood4"}
# Where the clods sit (pixels on the canvas): on the top and upper
# body, off the middle (where the stems stand). Each is a little lump, lit
# on top with its shade under it.
CLODS = [(6, 4), (43, 4), (13, 9), (37, 8), (23, 10), (30, 5), (18, 3), (48, 7), (4, 8), (28, 10)]
# Crumbs: lit grains on its top half and dark specks on its front half,
# about one per CRUMBS pixels, never touching, seeded so the patch is the
# same every build.
CRUMBS = 24
CRUMB_SEED = 11

# The line art's color: a toadstool's, and foliage's (its dried fronds' too).
OUTLINE = "rose2"
FOLIAGE_OUTLINE = ("fern0", "bark3", "nerve0")
FOLIAGE_FAMILIES = ("fern", "bark", "dirt", "nerve", "coral", "rose", "blush")
# How much the light changes each part (the normal map's blue).
# The art has its painted shading already, so keep the light gentle: the
# outline hardly changes, and the pale stems a little less than the caps.
RESPONSE = {"cap": 1.0, "spot": 1.0, "stem": 0.7, "gills": 1.0, "frond": 0.45, "outline": 0.3}
# The share of the plant's haze the outline takes (see the docstring).
OUTLINE_HAZE = 0.0
# How far a cap's sides turn out (1: fully sideways at its edge) and how
# much of a cap's top faces up rather than toward the viewer. Gentle: the
# painted shading already models the dome.
CAP_ROUND, CAP_TOP = 0.6, 0.45
# How round a stem is across (1: fully sideways at its edge).
STEM_ROUND = 0.8
# Gills face down by this much, and turn out a little with the cap.
GILLS_DOWN, GILLS_ROUND = 0.75, 0.3

# Foliage's dome over the whole clump: how far its sides turn out and how
# much of its top faces up. Gentle, like a cap's: the painting has its
# leaves' light and shade already.
FROND_ROUND, FROND_TOP = 0.5, 0.5
PARTS = ["clear", "cap", "spot", "stem", "gills", "frond", "outline"]

# Contact shadows, in light-ramp steps darker, row by row from the edge:
# down a stem from under its gills, and up a stem from its foot (the
# sprite's bottom row). Keep within SHADE_MAX (`lighting.py`).
# About one step at the seam: the stems are pale and the steps below cream
# are browns, so more reads as a hole. The outline takes none (it's dark
# already, and its steps down are near black).
UNDER_CAP = [1.2, 0.5]
FOOT = [1.0, 0.4]
# A cap tucked under another one (or its gills), by rows below it.
UNDER_OTHER = [1.2, 1.0, 0.4]
# Foliage's base: steps darker by distance from its foot (pixels, the dome
# of shade round where its stems leave the soil), within BASE_REACH.
BASE_SHADE, BASE_REACH = 1.2, (14, 6)
# Each of those steps holds this many rows: they were tuned in coarse
# pixels, twice the jar's.
ROWS_PER_STEP = 2
SHADE_MAX = 3.0

# The ramps a family steps up into in the sprite ramps, past its own
# lightest color (`sprite_ramps`): rose into the sprite-only blush (the
# background never does), and the sprite-only coral into rose.
HIGHLIGHTS = {"rose": "blush", "coral": "rose"}
# How many steps a color at the top of its own family holds before it steps
# into its highlights: blush is for strong light (a sunbeam on the cap), not
# the gentle lift of the sun and haze, which would turn half a cap pale.
HIGHLIGHT_HOLD = 1


def palette_names() -> dict[tuple[int, int, int], str]:
    data = json.loads(PALETTE.read_text())
    return {tuple(int(c["hex"][i : i + 2], 16) for i in (1, 3, 5)): c["name"] for c in data["colors"]}


def load(path: Path) -> tuple[np.ndarray, np.ndarray]:
    """The sprite's RGBA and each pixel's palette name ("" where clear).
    Exits if a pixel is half clear or off the palette."""
    rgba = np.asarray(Image.open(path).convert("RGBA"))
    names = palette_names()
    h, w = rgba.shape[:2]
    out = np.full((h, w), "", object)
    for y in range(h):
        for x in range(w):
            r, g, b, a = (int(v) for v in rgba[y, x])
            if a == 0:
                continue
            if a != 255:
                sys.exit(f"{path.name}: ({x}, {y}) is half clear")
            name = names.get((r, g, b))
            if name is None:
                sys.exit(f"{path.name}: ({x}, {y}) #{r:02x}{g:02x}{b:02x} is off the palette")
            out[y, x] = name
    return rgba, out


def parts(names: np.ndarray, shape: str = "toadstool") -> tuple[np.ndarray, np.ndarray]:
    """Which part (index into PARTS) each pixel is, and which are outline,
    read as a [shape] (the docstring)."""
    fam = np.vectorize(lambda n: re.sub(r"\d+$", "", n))(names)
    if shape == "foliage":
        leaf = np.isin(fam, FOLIAGE_FAMILIES)
        if (~leaf & (names != "")).any():
            sys.exit(f"foliage colors must be {', '.join(FOLIAGE_FAMILIES)}")
        out = np.where(leaf, PARTS.index("frond"), 0)
        return out, np.isin(names, FOLIAGE_OUTLINE)
    rose, cream = fam == "rose", fam == "cream"
    line = names == OUTLINE
    if (~(rose | cream) & (names != "")).any():
        sys.exit("plant colors must be rose (cap) or cream (stem, spots, gills)")
    out = np.zeros(names.shape, int)
    out[rose & ~line] = PARTS.index("cap")
    # Spots: cream the cap's rose (outline included) closes in.
    spot = cream & ndimage.binary_fill_holes(rose) & ~rose
    out[spot] = PARTS.index("spot")
    # Gills: cream with cap (or a spot) right above it.
    cap_or_spot = (rose & ~line) | spot
    above = np.zeros_like(cap_or_spot)
    above[1:] = cap_or_spot[:-1]
    gills = cream & ~spot & above
    out[gills] = PARTS.index("gills")
    out[cream & ~spot & ~gills] = PARTS.index("stem")
    # Outline: the part it lies closest to (ties go to the one above-left).
    solid = out != 0
    _, (iy, ix) = ndimage.distance_transform_edt(~solid, return_indices=True)
    out[line] = out[iy[line], ix[line]]
    return out, line


def normals(part: np.ndarray, line: np.ndarray) -> tuple[np.ndarray, np.ndarray]:
    """Unit normals (h, w, 3) and the light's response (h, w)."""
    h, w = part.shape
    n = np.zeros((h, w, 3))
    n[..., 2] = 1
    P = {name: part == PARTS.index(name) for name in PARTS}
    ys, xs = np.mgrid[0:h, 0:w].astype(float)

    # Caps (with their spots): a dome over each, its base at the cap's
    # bottom row. Found without the outline, which can join two caps.
    caps, count = cap_labels(part, line)
    for k in range(1, count + 1):
        m = caps == k
        cy, cx = np.nonzero(m)
        left, right = cx.min() - 0.5, cx.max() + 0.5
        top, bottom = cy.min() - 0.5, cy.max() + 0.5
        mid, half = (left + right) / 2, (right - left) / 2
        u = (xs + 0.5 - mid) / half * CAP_ROUND
        v = -(bottom - (ys + 0.5)) / (bottom - top) * CAP_TOP
        z = np.sqrt(np.clip(1 - u * u - v * v, 0.05, 1))
        n[m] = np.dstack([u, v, z])[m]
    # Foliage: one low dome over the whole clump, its base at its bottom row.
    if P["frond"].any():
        fy, fx = np.nonzero(P["frond"])
        left, right = fx.min() - 0.5, fx.max() + 0.5
        top, bottom = fy.min() - 0.5, fy.max() + 0.5
        mid, half = (left + right) / 2, (right - left) / 2
        u = (xs + 0.5 - mid) / half * FROND_ROUND
        v = -(bottom - (ys + 0.5)) / (bottom - top) * FROND_TOP
        z = np.sqrt(np.clip(1 - u * u - v * v, 0.05, 1))
        n[P["frond"]] = np.dstack([u, v, z])[P["frond"]]
    # Gills: facing down, turning out with the cap above them.
    gills, count = ndimage.label(P["gills"])
    for k in range(1, count + 1):
        m = gills == k
        cy, cx = np.nonzero(m)
        mid, half = (cx.min() + cx.max() + 1) / 2, (cx.max() - cx.min() + 1) / 2
        u = (xs + 0.5 - mid) / half * GILLS_ROUND
        z = np.sqrt(np.clip(1 - u * u - GILLS_DOWN**2, 0.05, 1))
        n[m] = np.dstack([u, np.full_like(u, GILLS_DOWN), z])[m]
    # Stems: upright cylinders, each row as wide as it is.
    stems, count = ndimage.label(P["stem"])
    for k in range(1, count + 1):
        m = stems == k
        for y in np.unique(np.nonzero(m)[0]):
            row = np.nonzero(m[y])[0]
            mid, half = (row.min() + row.max() + 1) / 2, (row.max() - row.min() + 1) / 2
            u = (row + 0.5 - mid) / half * STEM_ROUND
            n[y, row] = np.stack([u, np.zeros_like(u), np.sqrt(1 - u * u)], -1)
    # Outline pixels: the facing of the part they border, a little less lit.
    solid = ~line & (part != 0)
    _, (iy, ix) = ndimage.distance_transform_edt(~solid, return_indices=True)
    n[line] = n[iy[line], ix[line]]
    n /= np.linalg.norm(n, axis=2, keepdims=True)

    response = np.zeros((h, w))
    for name, r in RESPONSE.items():
        if name != "outline":
            response[P[name]] = r
    response[line] = RESPONSE["outline"]
    response[part == 0] = 0
    return n, response


def encode(n: np.ndarray, response: np.ndarray) -> Image.Image:
    """lighting.py's format: R, G the facing, B the response, opaque."""
    xy = np.clip(np.round((n[..., :2] * 0.5 + 0.5) * 255), 0, 255).astype(np.uint8)
    xy[response == 0] = 128
    b = np.round(response * 255).astype(np.uint8)
    return Image.fromarray(np.dstack([xy, b, np.full(b.shape, 255, np.uint8)]))


def cap_labels(part: np.ndarray, line: np.ndarray) -> tuple[np.ndarray, int]:
    """Each cap (with its spots, without the outline) as a label, 1.."""
    dome = (part == PARTS.index("cap")) | (part == PARTS.index("spot"))
    return ndimage.label(dome & ~line)


def owners(part: np.ndarray, line: np.ndarray) -> np.ndarray:
    """Which cap each pixel belongs to (its label), -1 for gills and stems,
    0 where clear; outline pixels belong to the nearest pixel that isn't."""
    caps, _ = cap_labels(part, line)
    out = np.where(caps > 0, caps, np.where(part != 0, -1, 0))
    solid = (part != 0) & ~line
    _, (iy, ix) = ndimage.distance_transform_edt(~solid, return_indices=True)
    return np.where(line, out[iy, ix], out)


def stretch(steps: list[float]) -> list[float]:
    """A row-by-row fade ([steps]) with each step held ROWS_PER_STEP rows."""
    return [v for v in steps for _ in range(ROWS_PER_STEP)]


def occlusion(part: np.ndarray, line: np.ndarray, foot: tuple[float, float] | None = None) -> np.ndarray:
    """Light-ramp steps darker per pixel: stems under their gills, and their
    feet; foliage at its base, round its [foot]. From the parts, not the
    colors."""
    if (part == PARTS.index("frond")).any():
        h, w = part.shape
        ys, xs = np.mgrid[0:h, 0:w].astype(float) + 0.5
        d = np.hypot((xs - foot[0]) / BASE_REACH[0], (ys - foot[1]) / BASE_REACH[1])
        out = BASE_SHADE * np.clip(1 - d, 0, 1)
        return np.where((part != 0) & ~line, out, 0)
    under_cap, foot, under_other = (stretch(v) for v in (UNDER_CAP, FOOT, UNDER_OTHER))
    h, w = part.shape
    out = np.zeros((h, w))
    stem = part == PARTS.index("stem")
    gills = part == PARTS.index("gills")
    stems, count = ndimage.label(stem)
    for k in range(1, count + 1):
        m = stems == k
        rows = np.unique(np.nonzero(m)[0])
        # Under a cap: the stem's first rows below its gills, column by
        # column (a stem's top row may be its gills' ends, beside them).
        below = gills
        for steps in under_cap:
            shifted = np.zeros_like(below)
            shifted[1:] = below[:-1]
            below = shifted & m
            out[below & ~line] = np.maximum(out[below & ~line], steps)
        # The foot, if it reaches the bottom row.
        if rows.max() == h - 1:
            for i, steps in enumerate(foot):
                y = h - 1 - i
                sel = m[y] & ~line[y]
                out[y][sel] = np.maximum(out[y][sel], steps)
    # Caps under another cap: shaded by how close its underside is above.
    caps, count = cap_labels(part, line)
    own = owners(part, line)
    gills_or = (own != 0) & ((part == PARTS.index("gills")) | (own > 0))
    for k in range(1, count + 1):
        m = caps == k
        above = gills_or & (own != k)
        for d, steps in enumerate(under_other, start=1):
            shifted = np.zeros_like(above)
            shifted[d:] = above[:-d]
            hit = m & shifted
            out[hit] = np.maximum(out[hit], steps)
            m = m & ~hit
    return np.clip(out, 0, SHADE_MAX) * (part != 0)


def haze_share(part: np.ndarray, line: np.ndarray) -> np.ndarray:
    """How much of the plant's haze each pixel takes: OUTLINE_HAZE on the
    outline, 1 elsewhere, 0 where clear."""
    return np.where(line, OUTLINE_HAZE, 1.0) * (part != 0)


LIGHT_HOLDS = ("slate3",)


def sprite_ramps() -> np.ndarray:
    """`light_ramps()` with steps up kept within each color's own family or
    its sprite-only highlights (HIGHLIGHTS), holding where there's none."""
    sys.path.insert(0, str(Path(__file__).parent))
    from lighting import RAMP_MIN_GAP, RAMP_STEPS, lab, light_ramps, palette_colors

    ramps = light_ramps()
    pal = palette_colors()
    data = json.loads(PALETTE.read_text())
    fam = [re.sub(r"\d+$", "", c["name"]) for c in data["colors"]]
    L = lab(pal)
    lum = (pal @ np.array([0.2126, 0.7152, 0.0722])) / 255

    def up(i: int) -> int:
        """The next lighter color for a sprite (`lighting.light_ramps`' cost): in
        its own family, or past its lightest, in its highlights."""
        for allowed in (fam[i], HIGHLIGHTS.get(fam[i])):
            best, cost = i, np.inf
            for j in range(len(pal)):
                if fam[j] != allowed or lum[j] - lum[i] < RAMP_MIN_GAP:
                    continue
                c = np.hypot(*(L[j, 1:] - L[i, 1:])) + abs(L[j, 0] - L[i, 0]) * 0.35
                if c < cost:
                    best, cost = j, c
            if best != i:
                return best
        return i

    steps = [up(i) for i in range(len(pal))]
    # A color that holds at the light, its family's lightest being only for
    # its painted shine: the Roly Poly's slate, which would bleach in the sun.
    for i, c in enumerate(data["colors"]):
        if c["name"] in LIGHT_HOLDS:
            steps[i] = i
    out = ramps.copy()
    for col in range(len(pal)):
        k, held = col, 0
        for r in range(RAMP_STEPS + 1, 2 * RAMP_STEPS + 1):
            nxt = steps[k]
            if fam[nxt] != fam[k] and held < HIGHLIGHT_HOLD:
                held += 1  # at the top of its family: hold before the highlights
            else:
                k = nxt
            out[r, col] = pal[k]
    return out


def tone(rgba: np.ndarray, recolor: dict[str, str]) -> np.ndarray:
    """[rgba] with each palette color in [recolor] swapped for another (by
    name), all at once."""
    colors = {v: k for k, v in palette_names().items()}
    out = rgba.copy()
    for old, new in recolor.items():
        hit = (rgba[..., :3] == colors[old]).all(-1) & (rgba[..., 3] > 0)
        out[hit, :3] = colors[new]
    return out


def encode_gray(v: np.ndarray) -> Image.Image:
    """Opaque gray: v (0..1) in every channel (`lighting.encode_gray`)."""
    g = np.round(np.clip(v, 0, 1) * 255).astype(np.uint8)
    return Image.fromarray(np.dstack([g, g, g, np.full(g.shape, 255, np.uint8)]))


def preview(name: str, rgba, part, line, n, response, out_dir: Path) -> None:
    """The sprite, its parts, its normals, and lit at sunset where the
    mushroom stands (light_model.py's math, no beams), 12x: before (the
    first draft: steep domes, full response, full haze, the background's
    ramps, no shadows) and after."""
    sys.path.insert(0, str(Path(__file__).parent))
    from lighting import DEPTH_BACK, DEPTH_FRONT, light_ramps
    from light_model import HAZE_TINT, SPRITE_HAZE_TINT, light

    out_dir.mkdir(parents=True, exist_ok=True)
    s = 6
    art = rgba.astype(float) / 255
    colors = np.array([[0, 0, 0, 0], [200, 60, 80, 255], [255, 240, 200, 255], [240, 200, 150, 255], [120, 80, 200, 255], [90, 170, 60, 255], [40, 20, 30, 255]], np.uint8)
    depth = (DEPTH_FRONT - 358) / (DEPTH_FRONT - DEPTH_BACK)

    def save(a, suffix):
        im = Image.fromarray(a if a.dtype == np.uint8 else (np.clip(a, 0, 1) * 255).astype(np.uint8))
        bg = Image.new("RGBA", im.size, (64, 90, 40, 255))
        bg.alpha_composite(im.convert("RGBA"))
        bg.resize((im.width * s, im.height * s), Image.NEAREST).save(out_dir / f"{name}_{suffix}.png")

    save(art, "painted")
    save(colors[part], "parts")
    save(np.dstack([n * 0.5 + 0.5, art[..., 3:]]), "normals")
    global CAP_ROUND, CAP_TOP, RESPONSE
    kept = CAP_ROUND, CAP_TOP, RESPONSE
    CAP_ROUND, CAP_TOP = 0.85, 0.8
    RESPONSE = {k: 1.0 for k in RESPONSE} | {"outline": 0.7}
    n0, r0 = normals(part, line)
    CAP_ROUND, CAP_TOP, RESPONSE = kept
    save(light(art, n0, r0, light_ramps() / 255, depth=depth, offset=(180, 292)), "before")
    shade = occlusion(part, line, FEET[name])
    far = haze_share(part, line) * depth
    sprite = HAZE_TINT * SPRITE_HAZE_TINT
    save(light(art, n, response, sprite_ramps() / 255, shade, far, offset=(90, 146), haze_tint=sprite), "after")


def soil_patch(size, middle, half):
    """A patch of turned earth: RGBA, normals and response ([size],
    [middle] and [half] in pixels)."""
    w, h = size
    names = {v: k for k, v in palette_names().items()}
    ys, xs = np.mgrid[0:h, 0:w].astype(float) + 0.5
    u = (xs - middle[0]) / half[0]
    v = (ys - middle[1]) / half[1]
    inside = u * u + v * v <= 1.0
    # A low mound seen from above and in front: its top faces up, its front
    # rim toward the viewer, its ends a little out.
    n = np.dstack([u * 0.45, -0.55 + 0.4 * np.clip(v, -1, 1) ** 3, np.ones_like(u)])
    n[..., 2] = np.sqrt(np.clip(1 - n[..., 0] ** 2 - n[..., 1] ** 2, 0.05, 1))
    n /= np.linalg.norm(n, axis=2, keepdims=True)
    sun = np.array(SOIL_LIGHT) / np.linalg.norm(SOIL_LIGHT)
    lit = (n * sun).sum(-1)
    lo, hi = np.percentile(lit[inside], [5, 95])
    band = np.clip(((lit - lo) / max(hi - lo, 1e-6) * len(SOIL_RAMP)).astype(int), 0, len(SOIL_RAMP) - 1)
    color = np.full((h, w), "", object)
    for k, name in enumerate(SOIL_RAMP):
        color[inside & (band == k)] = name
    color[inside & (v > 0.55)] = SOIL["front"]
    # The outline: only the oval's lower edge (the back meets the moss).
    edge = inside & ~ndimage.binary_erosion(inside, structure=np.array([[0, 0, 0], [1, 1, 1], [0, 1, 0]]))
    color[edge & (v > 0.2)] = SOIL["edge"]
    top = inside & ~edge & (v <= 0.55)
    # Crumbs: lit grains up top, dark specks in front, never touching.
    rng = np.random.default_rng(CRUMB_SEED)
    grains = np.zeros((h, w), bool)
    for y, x in zip(*np.nonzero(top)):
        if rng.random() < 1 / CRUMBS and not grains[max(0, y - 1) : y + 2, max(0, x - 1) : x + 2].any():
            grains[y, x] = True
            color[y, x] = SOIL["crumb"] if v[y, x] < 0 else SOIL["speck"]
    for x, y in CLODS:
        # A lump, two wide: lit on top, its shade under it.
        for cx in [x, x + 1]:
            if top[y, cx]:
                color[y, cx] = SOIL["lump"]
                if y + 1 < h and inside[y + 1, cx] and not edge[y + 1, cx]:
                    color[y + 1, cx] = SOIL["pit"]
    rgba = np.zeros((h, w, 4), np.uint8)
    for y in range(h):
        for x in range(w):
            if color[y, x]:
                rgba[y, x] = (*names[color[y, x]], 255)
    response = inside.astype(float)
    return rgba, n, response


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    out_dir = Path(sys.argv[sys.argv.index("--preview") + 1]) if "--preview" in sys.argv else None
    ramps = sprite_ramps().astype(np.uint8)
    Image.fromarray(np.dstack([ramps, np.full(ramps.shape[:2], 255, np.uint8)])).save(OUT_RAMPS, optimize=True)
    print(f"wrote {OUT_RAMPS.relative_to(ROOT)}")
    for name, path in PLANTS.items():
        rgba, names = load(path)
        over = None
        if name in UNDER:
            # An overlay: its shape is the plant's with it on, cut back to it.
            over = rgba[..., 3] > 0
            under, under_names = load(UNDER[name])
            rgba = np.where(over[..., None], rgba, under)
            names = np.where(over, names, under_names)
        part, line = parts(names, SHAPES[name])
        n, response = normals(part, line)
        rgba = tone(rgba, TONES.get(name, {}))
        if over is not None:
            rgba[~over] = 0
            response = np.where(over, response, 0)
        Image.fromarray(rgba).save(OUT / f"{name}.png", optimize=True)
        encode(n, response).save(OUT / f"{name}_normal.png", optimize=True)
        occ, haze = occlusion(part, line, FEET[name]) / SHADE_MAX, haze_share(part, line)
        if over is not None:
            occ, haze = np.where(over, occ, 0), np.where(over, haze, 0)
        encode_gray(occ).save(OUT / f"{name}_occlusion.png", optimize=True)
        encode_gray(haze).save(OUT / f"{name}_haze.png", optimize=True)
        print(f"wrote assets/images/plants/{name}.png and its normal, occlusion and haze maps")
        if out_dir:
            preview(name, rgba, part, line, n, response, out_dir)
    for name, spec in PATCHES.items():
        rgba, n, response = soil_patch(spec["size"], spec["middle"], spec["half"])
        Image.fromarray(rgba).save(OUT / f"{name}.png", optimize=True)
        encode(n, response).save(OUT / f"{name}_normal.png", optimize=True)
        encode_gray(np.zeros(response.shape)).save(OUT / f"{name}_occlusion.png", optimize=True)
        encode_gray(response).save(OUT / f"{name}_haze.png", optimize=True)
        print(f"wrote assets/images/plants/{name}.png and its normal, occlusion and haze maps")
    if out_dir:
        print(f"previews in {out_dir}")


if __name__ == "__main__":
    main()
