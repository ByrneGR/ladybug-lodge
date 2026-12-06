"""Study: the soil patch lit where it stands, before and after.

    .venv/bin/python art/studies/soil_patch/preview.py <old patch dir>

Lights the jar's art and, on the center bed's middle plot (bed2), the
soil patch with the grown mushroom's foot shadow drawn into its occlusion
(as `SoilPatchSprite` does) and the grown mushroom, with `light_model.py`;
once with the patch in [old patch dir] and once with the one in
`assets/images/plants/`. Writes `out/compare_bed.png`.
"""

from __future__ import annotations

import sys
from pathlib import Path

import numpy as np
from PIL import Image

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
sys.path.insert(0, str(ROOT / "art/pipeline"))
sys.path.insert(0, str(ROOT / "art/studies/background_fine"))

import build_lighting as bl  # noqa: E402
from build_fine import decode_gray, decode_normal, over, side_by_side, to_img  # noqa: E402
from build_plants import sprite_ramps  # noqa: E402
from light_model import HAZE_TINT, SPRITE_HAZE_TINT, light  # noqa: E402

D = 2
IMG = ROOT / "assets/images"
BED2 = (104, 166)  # the plot's foot, art pixels
PATCH_FOOT = (13, 3)
SHADOW = dict(half_w=13, half_h=3, offset=(1.5, 0.5), steps=2.4)  # the grown mushroom's
FAR = 0.45  # about the center hill's haze depth


def lit_jar() -> np.ndarray:
    art = np.asarray(Image.open(IMG / "terrarium.png").convert("RGBA")).astype(float) / 255
    n, response = decode_normal(IMG / "terrarium_normal.png")
    shade = decode_gray(IMG / "terrarium_occlusion.png", bl.SHADE_MAX)
    far = decode_gray(IMG / "terrarium_depth.png")
    return light(art, n, response, bl.light_ramps() / 255, shade, far, density=D)


def lit_sprite(stem: Path, cell, foot_art, shade_extra=None):
    w, h = cell
    rgba = np.asarray(Image.open(f"{stem}.png").convert("RGBA")).astype(float)[:h, :w] / 255
    n, response = decode_normal(Path(f"{stem}_normal.png"))
    shade = decode_gray(Path(f"{stem}_occlusion.png"), bl.SHADE_MAX)[:h, :w]
    if shade_extra is not None:
        shade = np.maximum(shade, shade_extra)
    haze = decode_gray(Path(f"{stem}_haze.png"))[:h, :w]
    at = (BED2[0] - foot_art[0], BED2[1] - foot_art[1])
    out = light(rgba, n[:h, :w], response[:h, :w] * (rgba[..., 3] > 0), sprite_ramps() / 255, shade, haze * FAR,
                offset=at, haze_tint=HAZE_TINT * SPRITE_HAZE_TINT, density=D)
    return out, at


def foot_shadow(cell) -> np.ndarray:
    """The mushroom's foot shadow in the patch's pixels, in steps."""
    w, h = cell
    ys, xs = np.mgrid[0:h, 0:w] + 0.5
    px, py = xs / D - PATCH_FOOT[0] - SHADOW["offset"][0], ys / D - PATCH_FOOT[1] - SHADOW["offset"][1]
    r = (px / SHADOW["half_w"]) ** 2 + (py / SHADOW["half_h"]) ** 2
    return np.where(r < 1, SHADOW["steps"] * (1 - r), 0)


def scene(patch_dir: Path, jar: np.ndarray) -> np.ndarray:
    canvas = jar.copy()
    cell = (26 * D, 7 * D)
    patch, at = lit_sprite(patch_dir / "soil_patch", cell, PATCH_FOOT, foot_shadow(cell))
    over(canvas, patch, (round(at[0] * D), round(at[1] * D)))
    mush, at = lit_sprite(IMG / "plants/mushroom_grown", (26 * D, 32 * D), (13, 32))
    over(canvas, mush, (round(at[0] * D), round(at[1] * D)))
    return canvas


def main() -> None:
    old = Path(sys.argv[1])
    jar = lit_jar()
    shots = [scene(old, jar), scene(IMG / "plants", jar)]
    l, t, r, b = 74, 140, 134, 178
    crops = [to_img(s[t * D : b * D, l * D : r * D]) for s in shots]
    crops = [c.resize((c.width * 6, c.height * 6), Image.NEAREST) for c in crops]
    (HERE / "out").mkdir(exist_ok=True)
    side_by_side(*crops, "before", "after").save(HERE / "out/compare_bed.png")
    raw = [Image.open(p / "soil_patch.png").convert("RGBA") for p in (old, IMG / "plants")]
    raw = [to_img(np.asarray(im)).resize((im.width * 12, im.height * 12), Image.NEAREST) for im in raw]
    side_by_side(*raw, "before (unlit)", "after (unlit)").save(HERE / "out/compare_patch.png")
    print("wrote", (HERE / "out").relative_to(ROOT))


if __name__ == "__main__":
    main()
