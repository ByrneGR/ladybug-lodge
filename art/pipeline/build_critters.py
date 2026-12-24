"""Builds the critters' sprites and their maps for the light shader.

    python art/pipeline/build_critters.py                    # write them all
    python art/pipeline/build_critters.py --preview <dir>    # also lit previews

For each stage of each critter (its manifest in `assets/content/critters/`), copies its source (a sheet of its frames
side by side, drawn on the palette: checked here) to
`assets/images/critters/<name>.png` and writes beside it, in
`build_plants.py`'s formats, with each frame's maps in the same place on
the sheet (each frame's shapes found on its own), and the same again
facing left as `<name>_left*.png` (`face_left`: mirrored, with the painted
light kept on the sun's side; or from its own source facing left, if its
stage has one, `leftSource` and `leftParts`):
- `<name>_normal.png`: the facing and how much the light changes each pixel;
- `<name>_occlusion.png`: contact shadows (light-ramp steps over SHADE_MAX);
- `<name>_haze.png`: each pixel's share of the critter's haze.

Every sheet is written at the jar's own pixels: each frame its manifest's
`size` (FRAME). A source drawn in coarse pixels (twice the jar's: its
frames half that size, as the ladybug's still are) is shaped at its own
pixels and then scaled up 2x, nearest neighbour, sheet and maps alike
(`scale_of`, `upscaled`), so it looks just as it did until it's redrawn
in fine pixels.

Critters are lit with the sprite ramps `build_plants.py` writes
(`assets/images/sprite_ramps.png`), so rerun that first after a palette
change.

The shapes come from simple solids, not from the colors' light and dark
(the sprite has its painted shading already, so the light stays gentle),
read from the critter's parts sheet (`parts.py`: dome, round_dome,
small_dome, flat, wing, outline, and marks), never from its colors, so any
body plan works without code. Each patch of a dome key is a dome; flat
parts face the viewer and are dim; wings face the viewer tipped up a
little (WING_FACING) and are bright; the outline takes the facing of the
part it borders and responds much less, so the line stays a line; marks
keep their part's shape but take little light and no haze.
"""

from __future__ import annotations

import sys
from pathlib import Path

import numpy as np
from PIL import Image
from scipy import ndimage

sys.path.insert(0, str(Path(__file__).parent))
from build_plants import encode, encode_gray, load, palette_names  # noqa: E402
from content import critter_stages  # noqa: E402
import parts as P  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / "art/source"
OUT = ROOT / "assets/images/critters"

# Every critter, from its manifest (`assets/content/critters/`): its source
# and the name its sheet is written under. Each source is a sheet of frames
# side by side, every one on the same canvas with the feet in the same
# place, in its stage's `poses` order. FRAME (width, height) and FOOT
# (facing right) are the written sheet's, in the jar's pixels.
CRITTERS = {m["sheet"]: SOURCE / m["source"] for m in critter_stages()}
PARTS_SHEETS = {m["sheet"]: SOURCE / m["parts"] for m in critter_stages()}
# A stage drawn both ways: its source and parts sheet facing left.
LEFT = {m["sheet"]: (SOURCE / m["leftSource"], SOURCE / m["leftParts"]) for m in critter_stages() if "leftSource" in m}
FRAME = {m["sheet"]: tuple(int(v) for v in m["size"]) for m in critter_stages()}
FOOT = {m["sheet"]: tuple(m["foot"]) for m in critter_stages()}
POSES = {m["sheet"]: len(m["poses"]) for m in critter_stages()}
# The palette families that carry each dome's painted light (a shell's reds
# and highlight): facing left, they stay lit from the upper left
# (`face_left`). From each manifest's `paintedLight`.
PAINTED = {m["sheet"]: tuple(m["paintedLight"]) for m in critter_stages()}

PARTS = P.PARTS
# How much the light changes each part (the normal map's blue).
RESPONSE = {"dome": 1.0, "round_dome": 0.8, "small_dome": 0.8, "flat": 0.4, "outline": 0.3, "mark": 0.3, "wing": 0.9}
# Wings are thin and flat: they face the viewer, tipped up a little toward
# the sun and the beams, so they catch the light.
WING_FACING = (0.0, -0.35, 1.0)
# How far each dome's sides turn out (1: fully sideways at its edge) and
# how much of its top faces up rather than toward the viewer.
ROUND = {"dome": 0.65, "round_dome": 0.55, "small_dome": 0.5}
TOP = {"dome": 0.35, "round_dome": 0.2, "small_dome": 0.2}
# The share of the critter's haze the outline and marks take: the haze
# lifts dark colors most, and the line art and spots should stay dark.
OUTLINE_HAZE = 0.0
# Contact shadows, in light-ramp steps darker: each dome's underside, by
# rows up from its lowest (where it hangs over the legs).
UNDERSIDE = [0.8, 0.3]
SHADE_MAX = 3.0


def scale_of(critter: str, source_width: int, source_height: int) -> int:
    """How many of the jar's pixels each of [critter]'s source pixels is
    each way: 1 for a source drawn at the jar's pixels, 2 for one drawn in
    coarse pixels. Exits if the source isn't its FRAME at either."""
    width, height = FRAME[critter]
    for k in (1, 2):
        if source_width * k == width * POSES[critter] and source_height * k == height:
            return k
    sys.exit(f"{critter}'s source is {source_width} x {source_height}: not {POSES[critter]} frames of {width} x {height}, nor half that")


def upscaled(a: np.ndarray, k: int) -> np.ndarray:
    """[a] (rows, columns, ...) scaled up [k] times each way, nearest
    neighbour."""
    return a if k == 1 else np.repeat(np.repeat(a, k, axis=0), k, axis=1)


def family(name: str) -> str:
    return name.rstrip("0123456789")


def normals(part: np.ndarray, mark: np.ndarray) -> tuple[np.ndarray, np.ndarray]:
    """The facing and response of every pixel (`build_plants.encode`)."""
    h, w = part.shape
    n = np.zeros((h, w, 3))
    n[..., 2] = 1
    response = np.zeros((h, w))
    yy, xx = np.mgrid[0:h, 0:w] + 0.5
    for name in P.DOMES:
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
    flat = part == PARTS.index("flat")
    response[flat] = RESPONSE["flat"]
    wing = part == PARTS.index("wing")
    n[wing] = np.array(WING_FACING) / np.linalg.norm(WING_FACING)
    response[wing] = RESPONSE["wing"]
    # The outline faces like the nearest part it closes in.
    line = part == PARTS.index("outline")
    inner = np.isin(part, [PARTS.index(p) for p in (*P.DOMES, "wing")])
    if inner.any():
        _, (iy, ix) = ndimage.distance_transform_edt(~inner, return_indices=True)
        n[line] = n[iy[line], ix[line]]
    response[line] = RESPONSE["outline"]
    response[inner & mark] = RESPONSE["mark"]
    return n, response


def occlusion(part: np.ndarray) -> np.ndarray:
    """Contact shadows in light-ramp steps darker: each dome's underside."""
    shade = np.zeros(part.shape)
    body = part == PARTS.index("dome")
    for x in range(part.shape[1]):
        ys = np.where(body[:, x])[0]
        for k, s in enumerate(UNDERSIDE):
            if len(ys) > k:
                shade[ys[-1 - k], x] = s
    return shade


def haze_share(part: np.ndarray, mark: np.ndarray) -> np.ndarray:
    """Each pixel's share of the critter's haze: none on the outline and
    the marks (OUTLINE_HAZE), which it would lift most."""
    filled = part != PARTS.index("clear")
    dark = (part == PARTS.index("outline")) | mark
    return np.where(dark, OUTLINE_HAZE, 1.0) * filled


def frames(names: np.ndarray, width: int) -> list[slice]:
    """The columns of each frame on a sheet of [width]-wide frames."""
    count, rest = divmod(names.shape[1], width)
    if rest:
        sys.exit(f"the sheet is {names.shape[1]} wide, not a whole number of {width}-wide frames")
    return [slice(i * width, (i + 1) * width) for i in range(count)]


def build(part: np.ndarray, mark: np.ndarray, width: int):
    """Every frame's normals, response, occlusion and haze, each frame
    shaped on its own, side by side like the sheet."""
    out = []
    for cols in frames(part, width):
        p, m = part[:, cols], mark[:, cols]
        n, response = normals(p, m)
        out.append((n, response, occlusion(p), haze_share(p, m)))
    return [np.concatenate(z, axis=1) for z in zip(*out)]


def face_left(names: np.ndarray, part: np.ndarray, painted: tuple[str, ...], mark: np.ndarray | None = None) -> np.ndarray:
    """One frame facing left: the frame mirrored, but with each dome's
    painted light kept on the sun's side (the upper left). Within each
    dome, a pixel in a [painted] family takes the color of the pixel
    mirrored back across that dome's own middle, where that's a painted
    color too, or the nearest painted color to it, where that's a mark;
    marks ([mark]: spots, eyes, a mouth) stay mirrored. The
    outline keeps its lighter, sunward arc too: where the outline is the
    same shape both ways (a head, a shell), each of its pixels keeps the
    color drawn there. [part] is the frame's parts facing right."""
    m = names[:, ::-1].copy()
    out = m.copy()
    marked = np.zeros(names.shape, bool) if mark is None else mark[:, ::-1]
    shaded = np.vectorize(lambda n: bool(n) and family(n) in painted)(m) & ~marked
    left = part[:, ::-1]
    for kind in P.DOMES:
        labels, count = ndimage.label(left == PARTS.index(kind))
        for i in range(1, count + 1):
            ys, xs = np.where(labels == i)
            a, b = xs.min(), xs.max()
            near = ndimage.distance_transform_edt(~(shaded & (labels == i)), return_distances=False, return_indices=True)
            for y, x in zip(ys, xs):
                src = a + b - x
                if shaded[y, x] and labels[y, src] == i and shaded[y, src]:
                    out[y, x] = m[y, src]
                elif shaded[y, x] and labels[y, src] == i and marked[y, src]:
                    under = m[tuple(near[:, y, src])]
                    if family(under) == family(m[y, x]):
                        out[y, x] = under
    line = PARTS.index("outline")
    both = (left == line) & (part == line)
    out[both] = names[both]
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
    from lighting import DEPTH_BACK, DEPTH_EASE, DEPTH_FRONT
    from build_plants import sprite_ramps
    from light_model import HAZE_TINT, SPRITE_HAZE_TINT, light

    out_dir.mkdir(parents=True, exist_ok=True)
    s = 12
    art = rgba.astype(float) / 255
    colors = np.array([[0, 0, 0, 0], [220, 60, 50, 255], [240, 210, 160, 255], [255, 140, 60, 255], [90, 60, 160, 255], [30, 20, 30, 255], [120, 220, 240, 255]], np.uint8)
    foot = (158, 362)
    critter = name.removesuffix("_left")
    h = part.shape[0]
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


def source(critter: str, path: Path, parts_path: Path) -> tuple[np.ndarray, np.ndarray, np.ndarray, int]:
    """[critter]'s source sheet at [path] and its parts sheet: its palette
    names, parts, marks and scale (`scale_of`)."""
    _, names = load(path)
    k = scale_of(critter, names.shape[1], names.shape[0])
    part, mark = P.read(np.array(Image.open(parts_path).convert("RGBA")))
    if part.shape != names.shape:
        sys.exit(f"{parts_path.name} is not the size of {path.name}")
    if ((part != 0) != (names != "")).any():
        sys.exit(f"{parts_path.name} doesn't cover exactly {path.name}'s pixels")
    return names, part, mark, k


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    out_dir = Path(sys.argv[sys.argv.index("--preview") + 1]) if "--preview" in sys.argv else None
    for critter, path in CRITTERS.items():
        right_names, part, mark, k = source(critter, path, PARTS_SHEETS[critter])
        # Shaped at the source's own pixels, then scaled up (`write`).
        width = FRAME[critter][0] // k
        if critter in LEFT:
            left_names, left_part, left_mark, left_k = source(critter, *LEFT[critter])
            if left_k != k:
                sys.exit(f"{critter}'s two sources are drawn at different pixels")
        else:
            cols = frames(right_names, width)
            left_names = np.concatenate([face_left(right_names[:, c], part[:, c], PAINTED[critter], mark[:, c]) for c in cols], axis=1)
            left_part = np.concatenate([part[:, c][:, ::-1] for c in cols], axis=1)
            left_mark = np.concatenate([mark[:, c][:, ::-1] for c in cols], axis=1)
        for name, names, p, m in ((critter, right_names, part, mark), (f"{critter}_left", left_names, left_part, left_mark)):
            write(name, colors(names), names, p, m, width, k, out_dir)
    if out_dir:
        print(f"previews in {out_dir}")


def write(name: str, rgba: np.ndarray, names: np.ndarray, part: np.ndarray, mark: np.ndarray, width: int, k: int, out_dir: Path | None) -> None:
    """Writes one sheet and its maps under OUT as [name]: shaped at its
    own pixels ([width]-wide frames), then scaled up [k] times."""
    n, response, shade, haze = build(part, mark, width)
    rgba, names, part, n, response, shade, haze = (upscaled(a, k) for a in (rgba, names, part, n, response, shade, haze))
    width *= k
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
