"""Builds the critters' sprites and their maps for the light shader.

    python art/pipeline/build_critters.py                    # write them all
    python art/pipeline/build_critters.py --preview <dir>    # also lit previews

For each critter in CRITTERS, copies its source (drawn on the palette:
checked here) to `assets/images/critters/<name>.png` and writes beside it,
in `build_plants.py`'s formats:
- `<name>_normal.png`: the facing and how much the light changes each pixel;
- `<name>_occlusion.png`: contact shadows (light-ramp steps over SHADE_MAX);
- `<name>_haze.png`: each pixel's share of the critter's haze.

Critters are lit with the sprite ramps `build_plants.py` writes
(`assets/images/sprite_ramps.png`), so rerun that first after a palette
change.

The shapes come from simple solids, not from the colors' light and dark
(the sprite has its painted shading already, so the light stays gentle).
The palette families only say which part a pixel is:
- the body: the largest patch of shell (its reds) with what it closes in
  (spots, highlight). A dome: its top faces up, its sides out;
- the head: the dark hood (chitin2, chitin3) and the cream face, with what
  they close in (eyes, mouth, cheeks). A rounder, smaller dome;
- beads: the other patches of shell (antenna tips), each a tiny dome;
- limbs: the rest of chitin1 (legs, antenna stalks), flat, facing the
  viewer, and dim to the light;
- the outline (OUTLINE): it takes the facing of the part it borders, and
  responds much less, so the line stays a line.
"""

from __future__ import annotations

import sys
from pathlib import Path

import numpy as np
from PIL import Image
from scipy import ndimage

sys.path.insert(0, str(Path(__file__).parent))
from build_plants import encode, encode_gray, load  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / "art/source"
OUT = ROOT / "assets/images/critters"

# Every critter: its source and the name it's written under. Keep in step
# with `CritterType` in `lib/world/critters.dart`.
CRITTERS = {"ladybug": SOURCE / "ladybug.png"}

OUTLINE = "chitin0"
# Which palette families (or colors) are which part.
HEAD = ("chitin2", "chitin3", "cream")

PARTS = ["clear", "body", "head", "bead", "limb", "outline"]
# How much the light changes each part (the normal map's blue).
RESPONSE = {"body": 1.0, "head": 0.8, "bead": 0.8, "limb": 0.4, "outline": 0.3, "mark": 0.3}
# Marks: the dark spots, eyes and mouth (MARK colors inside a dome) take
# RESPONSE["mark"], so they stay dark in the sun and keep their contrast.
MARK = "chitin1"
# How far each dome's sides turn out (1: fully sideways at its edge) and
# how much of its top faces up rather than toward the viewer.
ROUND = {"body": 0.65, "head": 0.55, "bead": 0.5}
TOP = {"body": 0.35, "head": 0.2, "bead": 0.2}
# The share of the critter's haze the outline and marks take: the haze
# lifts dark colors most, and the line art and spots should stay dark.
OUTLINE_HAZE = 0.0
# Contact shadows, in light-ramp steps darker: the body's underside, by
# rows up from its lowest (where it hangs over the legs).
UNDERSIDE = [0.8, 0.3]
SHADE_MAX = 3.0


def family(name: str) -> str:
    return name.rstrip("0123456789")


def parts(names: np.ndarray) -> np.ndarray:
    """Each pixel's part (an index into PARTS).

    The body is the largest patch of shell reds (diagonals join it); other
    patches are beads. The head is the hood and face colors. The rest (the
    dark spots, eyes and mouth, the highlights and cheeks) joins the body
    or head it's closed in by: a pixel with at least two of its four
    neighbors in a dome takes the dome most of them are in, again until
    nothing changes. What's left is limbs: legs and antenna stalks, which
    touch a dome on one side at most."""
    is_ = lambda pred: np.vectorize(lambda n: bool(n) and pred(n))(names)  # noqa: E731
    reds = is_(lambda n: family(n) == "shell")
    headc = is_(lambda n: n in HEAD or family(n) in HEAD)
    line = names == OUTLINE
    filled = names != ""
    body_i, head_i = PARTS.index("body"), PARTS.index("head")
    part = np.zeros(names.shape, int)
    part[filled] = PARTS.index("limb")
    part[line] = PARTS.index("outline")
    labels, count = ndimage.label(reds, structure=np.ones((3, 3)))
    sizes = ndimage.sum(reds, labels, range(1, count + 1))
    biggest = int(np.argmax(sizes)) + 1
    part[reds] = PARTS.index("bead")
    part[labels == biggest] = body_i
    part[headc] = head_i
    loose = filled & ~line & ~reds & ~headc
    h, w = names.shape
    changed = True
    while changed:
        changed = False
        for y, x in zip(*np.where(loose)):
            near = [part[y + dy, x + dx] for dy, dx in ((-1, 0), (1, 0), (0, -1), (0, 1)) if 0 <= y + dy < h and 0 <= x + dx < w]
            b, hd = near.count(body_i), near.count(head_i)
            if b + hd >= 2:
                part[y, x] = body_i if b >= hd else head_i
                loose[y, x] = False
                changed = True
    return part


def normals(part: np.ndarray, names: np.ndarray) -> tuple[np.ndarray, np.ndarray]:
    """The facing and response of every pixel (`build_plants.encode`)."""
    h, w = part.shape
    n = np.zeros((h, w, 3))
    n[..., 2] = 1
    response = np.zeros((h, w))
    yy, xx = np.mgrid[0:h, 0:w] + 0.5
    for name in ("body", "head", "bead"):
        mask = part == PARTS.index(name)
        labels, count = ndimage.label(mask)
        for i in range(1, count + 1):
            m = labels == i
            ys, xs = np.where(m)
            cx, cy = xs.mean() + 0.5, ys.mean() + 0.5
            rx, ry = (np.ptp(xs) + 1) / 2, (np.ptp(ys) + 1) / 2
            u = np.clip((xx - cx) / rx, -1, 1)
            v = np.clip((yy - cy) / ry, -1, 1)
            d = np.dstack([u * ROUND[name], v * ROUND[name] - TOP[name], np.ones_like(u)])
            d /= np.linalg.norm(d, axis=2, keepdims=True)
            n[m] = d[m]
        response[mask] = RESPONSE[name]
    limb = part == PARTS.index("limb")
    response[limb] = RESPONSE["limb"]
    # The outline faces like the nearest part it closes in.
    line = part == PARTS.index("outline")
    inner = np.isin(part, [PARTS.index(p) for p in ("body", "head", "bead")])
    if inner.any():
        _, (iy, ix) = ndimage.distance_transform_edt(~inner, return_indices=True)
        n[line] = n[iy[line], ix[line]]
    response[line] = RESPONSE["outline"]
    response[inner & (names == MARK)] = RESPONSE["mark"]
    return n, response


def occlusion(part: np.ndarray) -> np.ndarray:
    """Contact shadows in light-ramp steps darker: the body's underside."""
    shade = np.zeros(part.shape)
    body = part == PARTS.index("body")
    for x in range(part.shape[1]):
        ys = np.where(body[:, x])[0]
        for k, s in enumerate(UNDERSIDE):
            if len(ys) > k:
                shade[ys[-1 - k], x] = s
    return shade


def haze_share(part: np.ndarray, names: np.ndarray) -> np.ndarray:
    """Each pixel's share of the critter's haze: none on the outline and
    the marks (OUTLINE_HAZE), which it would lift most."""
    filled = part != PARTS.index("clear")
    dark = (part == PARTS.index("outline")) | ((names == MARK) & np.isin(part, [PARTS.index("body"), PARTS.index("head")]))
    return np.where(dark, OUTLINE_HAZE, 1.0) * filled


def preview(name: str, rgba, names, part, n, response, out_dir: Path) -> None:
    """The sprite, its parts, its normals and lit at sunset on the path
    left of the mushroom (light_model.py's math, no beams), 12x."""
    from build_lighting import DEPTH_BACK, DEPTH_EASE, DEPTH_FRONT
    from build_plants import sprite_ramps
    from light_model import HAZE_TINT, SPRITE_HAZE_TINT, light

    out_dir.mkdir(parents=True, exist_ok=True)
    s = 12
    art = rgba.astype(float) / 255
    colors = np.array([[0, 0, 0, 0], [220, 60, 50, 255], [240, 210, 160, 255], [255, 140, 60, 255], [90, 60, 160, 255], [30, 20, 30, 255]], np.uint8)
    foot = (79, 181)
    h, w = part.shape
    offset = (foot[0] - w // 2, foot[1] - h)
    depth = np.clip((DEPTH_FRONT - foot[1]) / (DEPTH_FRONT - DEPTH_BACK), 0, 1) ** DEPTH_EASE

    def save(a, suffix):
        im = Image.fromarray(a if a.dtype == np.uint8 else (np.clip(a, 0, 1) * 255).astype(np.uint8))
        bg = Image.new("RGBA", im.size, (64, 90, 40, 255))
        bg.alpha_composite(im.convert("RGBA"))
        bg.resize((im.width * s, im.height * s), Image.NEAREST).save(out_dir / f"{name}_{suffix}.png")

    save(art, "painted")
    save(colors[part], "parts")
    save(np.dstack([n * 0.5 + 0.5, art[..., 3:]]), "normals")
    lit = light(art, n, response, sprite_ramps() / 255, occlusion(part), haze_share(part, names) * depth, offset=offset, haze_tint=HAZE_TINT * SPRITE_HAZE_TINT)
    save(lit, "lit")


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    out_dir = Path(sys.argv[sys.argv.index("--preview") + 1]) if "--preview" in sys.argv else None
    for name, path in CRITTERS.items():
        rgba, names = load(path)
        part = parts(names)
        n, response = normals(part, names)
        Image.fromarray(rgba).save(OUT / f"{name}.png", optimize=True)
        encode(n, response).save(OUT / f"{name}_normal.png", optimize=True)
        encode_gray(occlusion(part) / SHADE_MAX).save(OUT / f"{name}_occlusion.png", optimize=True)
        encode_gray(haze_share(part, names)).save(OUT / f"{name}_haze.png", optimize=True)
        print(f"wrote assets/images/critters/{name}.png and its normal, occlusion and haze maps")
        if out_dir:
            preview(name, rgba, names, part, n, response, out_dir)
    if out_dir:
        print(f"previews in {out_dir}")


if __name__ == "__main__":
    main()
