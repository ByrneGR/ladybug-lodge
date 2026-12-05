"""Builds the plants' sprites and normal maps for the light shader.

    python art/pipeline/build_plants.py                    # write them all
    python art/pipeline/build_plants.py --preview <dir>    # also lit previews

For each plant stage in PLANTS, copies its source (already on the palette:
`--check`ed here) to `assets/images/plants/<name>.png` and writes
`<name>_normal.png` beside it, in `build_lighting.py`'s format: the same size
as the sprite, fully opaque (Flutter premultiplies alpha), R and G the facing
(x right, y down, -1..1 mapped to 0..255), B how much the light changes it
(0 where the sprite is clear).

The shapes come from simple solids, not from the colors' light and dark.
The palette families only say which part a pixel is:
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

Each stage also gets:
- `<name>_occlusion.png`: contact shadows in `build_lighting.py`'s
  occlusion format (light-ramp steps darker, over SHADE_MAX): the top of
  each stem, under its cap's gills, and the foot of each stem, where it
  meets the ground;
- `<name>_haze.png`: how much of the plant's haze each pixel takes (gray,
  1 for most). The outline takes OUTLINE_HAZE: the haze lifts dark colors
  most, and the line art should stay a line. The game scales it by the
  plant's haze depth to make its depth map.

And for every sprite, `assets/images/sprite_ramps.png`: the light ramps
(`build_lighting.light_ramps`) with steps up kept within each color's own
family, or the sprite-only ramp that's its highlights (HIGHLIGHTS: rose
steps up into blush, where the background's ramps would step it into
orange glow); with neither, the color holds. Steps down are the same.
Rerun this after `build_lighting.py`.

Rerun after drawing or changing a plant's source.
"""

from __future__ import annotations

import json
import re
import shutil
import sys
from pathlib import Path

import numpy as np
from PIL import Image
from scipy import ndimage

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / "art/source"
OUT = ROOT / "assets/images/plants"
OUT_RAMPS = ROOT / "assets/images/sprite_ramps.png"
PALETTE = ROOT / "art/palette/palette.json"

# Every plant stage: its source and the name it's written under. Keep in
# step with `PlantType`'s stages in `lib/world/plants.dart`.
PLANTS = {"mushroom_cluster": SOURCE / "mushroom_cluster.png"}

# The line art's color.
OUTLINE = "rose2"
# How much the light changes each part (the normal map's blue).
# The art has its painted shading already, so keep the light gentle: the
# outline hardly changes, and the pale stems a little less than the caps.
RESPONSE = {"cap": 1.0, "spot": 1.0, "stem": 0.7, "gills": 1.0, "outline": 0.3}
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

PARTS = ["clear", "cap", "spot", "stem", "gills", "outline"]

# Contact shadows, in light-ramp steps darker, row by row from the edge:
# down a stem from under its gills, and up a stem from its foot (the
# sprite's bottom row). Keep within SHADE_MAX (`build_lighting.py`).
# About one step at the seam: the stems are pale and the steps below cream
# are browns, so more reads as a hole. The outline takes none (it's dark
# already, and its steps down are near black).
UNDER_CAP = [1.2, 0.5]
FOOT = [1.0, 0.4]
# A cap tucked under another one (or its gills), by rows below it.
UNDER_OTHER = [1.2, 1.0, 0.4]
SHADE_MAX = 3.0

# Sprite-only ramps a family steps up into in the sprite ramps, past its own
# lightest color (`sprite_ramps`). The background never does.
HIGHLIGHTS = {"rose": "blush"}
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


def parts(names: np.ndarray) -> tuple[np.ndarray, np.ndarray]:
    """Which part (index into PARTS) each pixel is, and which are outline."""
    fam = np.vectorize(lambda n: re.sub(r"\d+$", "", n))(names)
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
    """build_lighting.py's format: R, G the facing, B the response, opaque."""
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


def occlusion(part: np.ndarray, line: np.ndarray) -> np.ndarray:
    """Light-ramp steps darker per pixel: stems under their gills, and their
    feet. From the parts, not the colors."""
    h, w = part.shape
    out = np.zeros((h, w))
    stem = part == PARTS.index("stem")
    gills = part == PARTS.index("gills")
    stems, count = ndimage.label(stem)
    for k in range(1, count + 1):
        m = stems == k
        rows = np.unique(np.nonzero(m)[0])
        top = rows.min()
        # Under a cap: the stem's first rows below gills.
        if top > 0 and (gills[top - 1] & (m[top] | np.roll(m[top], 1) | np.roll(m[top], -1))).any():
            for i, steps in enumerate(UNDER_CAP):
                if top + i in rows:
                    out[top + i][m[top + i] & ~line[top + i]] = steps
        # The foot, if it reaches the bottom row.
        if rows.max() == h - 1:
            for i, steps in enumerate(FOOT):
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
        for d, steps in enumerate(UNDER_OTHER, start=1):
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


def sprite_ramps() -> np.ndarray:
    """`light_ramps()` with steps up kept within each color's own family or
    its sprite-only highlights (HIGHLIGHTS), holding where there's none."""
    sys.path.insert(0, str(Path(__file__).parent))
    from build_lighting import RAMP_MIN_GAP, RAMP_STEPS, lab, light_ramps, palette_colors

    ramps = light_ramps()
    pal = palette_colors()
    data = json.loads(PALETTE.read_text())
    fam = [re.sub(r"\d+$", "", c["name"]) for c in data["colors"]]
    L = lab(pal)
    lum = (pal @ np.array([0.2126, 0.7152, 0.0722])) / 255

    def up(i: int) -> int:
        """The next lighter color for a sprite (build_lighting's cost): in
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


def encode_gray(v: np.ndarray) -> Image.Image:
    """Opaque gray: v (0..1) in every channel (`build_lighting.encode_gray`)."""
    g = np.round(np.clip(v, 0, 1) * 255).astype(np.uint8)
    return Image.fromarray(np.dstack([g, g, g, np.full(g.shape, 255, np.uint8)]))


def preview(name: str, rgba, part, line, n, response, out_dir: Path) -> None:
    """The sprite, its parts, its normals, and lit at sunset where the
    mushroom stands (light_model.py's math, no beams), 12x: before (the
    first draft: steep domes, full response, full haze, the background's
    ramps, no shadows) and after."""
    sys.path.insert(0, str(Path(__file__).parent))
    from build_lighting import DEPTH_BACK, DEPTH_FRONT, light_ramps
    from light_model import HAZE_TINT, SPRITE_HAZE_TINT, light

    out_dir.mkdir(parents=True, exist_ok=True)
    s = 12
    art = rgba.astype(float) / 255
    colors = np.array([[0, 0, 0, 0], [200, 60, 80, 255], [255, 240, 200, 255], [240, 200, 150, 255], [120, 80, 200, 255], [40, 20, 30, 255]], np.uint8)
    depth = (DEPTH_FRONT - 179) / (DEPTH_FRONT - DEPTH_BACK)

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
    save(light(art, n0, r0, light_ramps() / 255, depth=depth, offset=(90, 146)), "before")
    shade = occlusion(part, line)
    far = haze_share(part, line) * depth
    sprite = HAZE_TINT * SPRITE_HAZE_TINT
    save(light(art, n, response, sprite_ramps() / 255, shade, far, offset=(90, 146), haze_tint=sprite), "after")


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    out_dir = Path(sys.argv[sys.argv.index("--preview") + 1]) if "--preview" in sys.argv else None
    ramps = sprite_ramps().astype(np.uint8)
    Image.fromarray(np.dstack([ramps, np.full(ramps.shape[:2], 255, np.uint8)])).save(OUT_RAMPS, optimize=True)
    print(f"wrote {OUT_RAMPS.relative_to(ROOT)}")
    for name, path in PLANTS.items():
        rgba, names = load(path)
        part, line = parts(names)
        n, response = normals(part, line)
        shutil.copyfile(path, OUT / f"{name}.png")
        encode(n, response).save(OUT / f"{name}_normal.png", optimize=True)
        encode_gray(occlusion(part, line) / SHADE_MAX).save(OUT / f"{name}_occlusion.png", optimize=True)
        encode_gray(haze_share(part, line)).save(OUT / f"{name}_haze.png", optimize=True)
        print(f"wrote assets/images/plants/{name}.png and its normal, occlusion and haze maps")
        if out_dir:
            preview(name, rgba, part, line, n, response, out_dir)
    if out_dir:
        print(f"previews in {out_dir}")


if __name__ == "__main__":
    main()
