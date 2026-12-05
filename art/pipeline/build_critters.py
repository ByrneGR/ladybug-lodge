"""Builds the critters' sprites and their maps for the light shader.

    python art/pipeline/build_critters.py                    # write them all
    python art/pipeline/build_critters.py --preview <dir>    # also lit previews

For each critter in CRITTERS, copies its source (a sheet of its frames
side by side, FRAME each, drawn on the palette: checked here) to
`assets/images/critters/<name>.png` and writes beside it, in
`build_plants.py`'s formats, with each frame's maps in the same place on
the sheet (each frame's shapes found on its own), and the same again
facing left as `<name>_left*.png` (`face_left`: mirrored, with the painted
light kept on the sun's side):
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
- limbs: the rest of chitin1 (legs, antenna stalks, the underside the
  lifted shell shows), flat, facing the viewer, and dim to the light;
- wings: cream that doesn't touch the hood (the face's cream does): flat
  membranes facing the viewer, tipped up a little (WING_FACING), and
  bright to the light;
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
from build_plants import encode, encode_gray, load, palette_names  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / "art/source"
OUT = ROOT / "assets/images/critters"

# Every critter: its source and the name it's written under. Keep in step
# with `CritterType` in `lib/world/critters.dart`.
# Each source is a sheet of frames side by side, every one on the same
# canvas (FRAME: width, height) with the feet in the same place, in the
# order `CritterPose` lists them in `lib/world/critters.dart`.
CRITTERS = {"ladybug": SOURCE / "ladybug.png"}
FRAME = {"ladybug": (35, 25)}
# Where its feet are on a frame facing right (`CritterType.foot`).
FOOT = {"ladybug": (22, 25)}

OUTLINE = "chitin0"
# Which palette families (or colors) are which part. The face's cream is
# head only where it touches the hood (HOOD): cream anywhere else is wing.
HOOD = ("chitin2", "chitin3")
HEAD = (*HOOD, "cream")

PARTS = ["clear", "body", "head", "bead", "limb", "outline", "wing"]
# How much the light changes each part (the normal map's blue).
RESPONSE = {"body": 1.0, "head": 0.8, "bead": 0.8, "limb": 0.4, "outline": 0.3, "mark": 0.3, "wing": 0.9}
# Wings are thin and flat: they face the viewer, tipped up a little toward
# the sun and the beams, so they catch the light.
WING_FACING = (0.0, -0.35, 1.0)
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
    hood = is_(lambda n: n in HOOD)
    cream = is_(lambda n: family(n) == "cream")
    labels_c, count_c = ndimage.label(cream)
    near_hood = ndimage.binary_dilation(hood, structure=np.ones((3, 3)))
    face = np.isin(labels_c, [i for i in range(1, count_c + 1) if (near_hood & (labels_c == i)).any()])
    wing = cream & ~face
    headc = hood | face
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
    part[wing] = PARTS.index("wing")
    loose = filled & ~line & ~reds & ~headc & ~wing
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
    wing = part == PARTS.index("wing")
    n[wing] = np.array(WING_FACING) / np.linalg.norm(WING_FACING)
    response[wing] = RESPONSE["wing"]
    # The outline faces like the nearest part it closes in.
    line = part == PARTS.index("outline")
    inner = np.isin(part, [PARTS.index(p) for p in ("body", "head", "bead", "wing")])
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


def frames(names: np.ndarray, width: int) -> list[slice]:
    """The columns of each frame on a sheet of [width]-wide frames."""
    count, rest = divmod(names.shape[1], width)
    if rest:
        sys.exit(f"the sheet is {names.shape[1]} wide, not a whole number of {width}-wide frames")
    return [slice(i * width, (i + 1) * width) for i in range(count)]


def build(names: np.ndarray, width: int):
    """Every frame's parts, normals, response, occlusion and haze, each
    frame found and shaped on its own, side by side like the sheet."""
    out = []
    for cols in frames(names, width):
        f = names[:, cols]
        part = parts(f)
        n, response = normals(part, f)
        out.append((part, n, response, occlusion(part), haze_share(part, f)))
    return [np.concatenate(z, axis=1) for z in zip(*out)]


# The colors that carry a dome's painted light (the shell's reds and its
# highlight, the hood's darks): facing left, they stay lit from the upper
# left (`face_left`).
SHADING = ("shell", "blush", "chitin2", "chitin3")


def face_left(names: np.ndarray) -> np.ndarray:
    """One frame facing left: the frame mirrored, but with each dome's
    painted light kept on the sun's side (the upper left). Within each
    body, head and bead, a pixel in a SHADING color takes the color of the
    pixel mirrored back across that dome's own middle, where that's a
    SHADING color too; marks (spots, eyes), the outline, the face and the
    seam where the head meets the body stay mirrored."""
    m = names[:, ::-1].copy()
    out = m.copy()
    shaded = np.vectorize(lambda n: bool(n) and family(n) in SHADING)(m)
    part = parts(m)
    for kind in ("body", "head", "bead"):
        labels, count = ndimage.label(part == PARTS.index(kind))
        for i in range(1, count + 1):
            ys, xs = np.where(labels == i)
            a, b = xs.min(), xs.max()
            for y, x in zip(ys, xs):
                src = a + b - x
                if shaded[y, x] and labels[y, src] == i and shaded[y, src]:
                    out[y, x] = m[y, src]
    return out


def colors(names: np.ndarray) -> np.ndarray:
    """RGBA for each pixel's palette name (clear where none)."""
    rgb = {v: k for k, v in palette_names().items()}
    out = np.zeros(names.shape + (4,), np.uint8)
    for (y, x), n in np.ndenumerate(names):
        if n:
            out[y, x] = (*rgb[n], 255)
    return out


def preview(name: str, rgba, names, part, n, response, shade, haze, width: int, out_dir: Path) -> None:
    """The sprite, its parts, its normals and lit at sunset on the path
    left of the mushroom (light_model.py's math, no beams), 12x."""
    from build_lighting import DEPTH_BACK, DEPTH_EASE, DEPTH_FRONT
    from build_plants import sprite_ramps
    from light_model import HAZE_TINT, SPRITE_HAZE_TINT, light

    out_dir.mkdir(parents=True, exist_ok=True)
    s = 12
    art = rgba.astype(float) / 255
    colors = np.array([[0, 0, 0, 0], [220, 60, 50, 255], [240, 210, 160, 255], [255, 140, 60, 255], [90, 60, 160, 255], [30, 20, 30, 255], [120, 220, 240, 255]], np.uint8)
    foot = (79, 181)
    h = part.shape[0]
    critter = name.removesuffix("_left")
    fx = FOOT[critter][0] if critter == name else width - FOOT[critter][0]
    offset = (foot[0] - fx, foot[1] - h)
    depth = np.clip((DEPTH_FRONT - foot[1]) / (DEPTH_FRONT - DEPTH_BACK), 0, 1) ** DEPTH_EASE

    def save(a, suffix):
        im = Image.fromarray(a if a.dtype == np.uint8 else (np.clip(a, 0, 1) * 255).astype(np.uint8))
        bg = Image.new("RGBA", im.size, (64, 90, 40, 255))
        bg.alpha_composite(im.convert("RGBA"))
        bg.resize((im.width * s, im.height * s), Image.NEAREST).save(out_dir / f"{name}_{suffix}.png")

    save(art, "painted")
    save(colors[part], "parts")
    save(np.dstack([n * 0.5 + 0.5, art[..., 3:]]), "normals")
    # Each frame is lit where the critter stands, like the game does.
    lit = np.concatenate(
        [light(art[:, c], n[:, c], response[:, c], sprite_ramps() / 255, shade[:, c], haze[:, c] * depth, offset=offset, haze_tint=HAZE_TINT * SPRITE_HAZE_TINT) for c in frames(names, width)],
        axis=1,
    )
    save(lit, "lit")


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    out_dir = Path(sys.argv[sys.argv.index("--preview") + 1]) if "--preview" in sys.argv else None
    for critter, path in CRITTERS.items():
        right, right_names = load(path)
        width, height = FRAME[critter]
        if right_names.shape[0] != height:
            sys.exit(f"{path.name} is {right_names.shape[0]} tall, not {height}")
        left_names = np.concatenate([face_left(right_names[:, c]) for c in frames(right_names, width)], axis=1)
        for name, names in ((critter, right_names), (f"{critter}_left", left_names)):
            write(name, colors(names), names, width, out_dir)
    if out_dir:
        print(f"previews in {out_dir}")


def write(name: str, rgba: np.ndarray, names: np.ndarray, width: int, out_dir: Path | None) -> None:
    """Writes one sheet and its maps under OUT as [name]."""
    part, n, response, shade, haze = build(names, width)
    Image.fromarray(rgba).save(OUT / f"{name}.png", optimize=True)
    encode(n, response).save(OUT / f"{name}_normal.png", optimize=True)
    encode_gray(shade / SHADE_MAX).save(OUT / f"{name}_occlusion.png", optimize=True)
    encode_gray(haze).save(OUT / f"{name}_haze.png", optimize=True)
    count = len(frames(names, width))
    print(f"wrote assets/images/critters/{name}.png ({count} frames) and its normal, occlusion and haze maps")
    if out_dir:
        preview(name, rgba, names, part, n, response, shade, haze, width, out_dir)


if __name__ == "__main__":
    main()
