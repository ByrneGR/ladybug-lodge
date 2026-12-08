"""Builds the debris the rake sweeps: its sheets and maps for the light shader.

    python art/pipeline/build_debris.py [--preview <dir>]

For each kind (a manifest in `assets/content/debris/`), reads its source,
`art/source/debris_<id>.png` (drawn by `art/source/draw_debris.py`: its
`looks`, each `size`, side by side, already on the palette: checked here),
and writes `assets/images/debris/<id>.png`: those looks, then a row of them
mirrored (`Debris.flip`), with its maps laid out the same, in
`build_plants.py`'s formats:
- `<id>_normal.png`: it lies flat, so each piece faces up (toward the jar's
  back in its 3/4 view: the soil patch's top) with a low hump across its
  width and depth (`HUMP`), its sides a little out; mirrored looks face the
  other way across. The light changes it gently (`RESPONSE`); its outline
  (the manifest's `outline`) hardly (`OUTLINE_RESPONSE`), so the line stays
  a line.
- `<id>_occlusion.png`: none (it's a few pixels thick).
- `<id>_haze.png`: 1, none on the outline (`build_plants.OUTLINE_HAZE`).
Critters use the sprite ramps `build_plants.py` writes; so does debris.
Rerun after `draw_debris.py` or `build_plants.py`.
"""

from __future__ import annotations

import sys
from pathlib import Path

import numpy as np
from PIL import Image

sys.path.insert(0, str(Path(__file__).parent))
from build_plants import OUTLINE_HAZE, encode, encode_gray, load  # noqa: E402
from content import manifests  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / "art/source"
OUT = ROOT / "assets/images/debris"

# How far a piece's top turns toward the viewer (0: straight up) and its
# hump: how far its ends turn out sideways and its near and far edges
# toward and away from the viewer. Gentle: it's painted lit already.
UP, HUMP = 0.55, (0.35, 0.25)
RESPONSE, OUTLINE_RESPONSE = 0.6, 0.3


def look_normals(alpha: np.ndarray, flip: bool) -> np.ndarray:
    """Unit normals (h, w, 3) of one look lying flat ([alpha] its opaque
    pixels), mirrored across if [flip]."""
    h, w = alpha.shape
    ys, xs = np.nonzero(alpha)
    left, right = xs.min() - 0.5, xs.max() + 0.5
    top, bottom = ys.min() - 0.5, ys.max() + 0.5
    gy, gx = np.mgrid[0:h, 0:w].astype(float) + 0.5
    u = (gx - (left + right) / 2) / ((right - left) / 2) * HUMP[0]
    v = (gy - (top + bottom) / 2) / ((bottom - top) / 2) * HUMP[1]
    n = np.dstack([u, -UP + v, np.ones_like(u)])
    n[..., 2] = np.sqrt(np.clip(1 - n[..., 0] ** 2 - n[..., 1] ** 2, 0.05, 1))
    n /= np.linalg.norm(n, axis=2, keepdims=True)
    if flip:
        n[..., 0] *= -1
    return n


def build(kind: dict) -> dict[str, np.ndarray]:
    """[kind]'s sheet (RGBA) and its maps, looks then mirrored looks."""
    w, h = kind["size"]
    looks = kind["looks"]
    rgba, names = load(SOURCE / f"debris_{kind['id']}.png")
    if rgba.shape[:2] != (h, w * looks):
        sys.exit(f"debris_{kind['id']}.png must be {looks} looks of {w} x {h}")
    rows = {"rgba": [], "normal": [], "occlusion": [], "haze": []}
    for flip in (False, True):
        cells = {k: [] for k in rows}
        for i in range(looks):
            cell = rgba[:, i * w : (i + 1) * w]
            name = names[:, i * w : (i + 1) * w]
            if flip:
                cell, name = cell[:, ::-1], name[:, ::-1]
            solid = cell[..., 3] > 0
            line = name == kind["outline"]
            response = np.where(line, OUTLINE_RESPONSE, RESPONSE) * solid
            cells["rgba"].append(cell)
            cells["normal"].append(np.asarray(encode(look_normals(solid, flip), response)))
            cells["occlusion"].append(np.asarray(encode_gray(np.zeros(solid.shape))))
            cells["haze"].append(np.asarray(encode_gray(np.where(line, OUTLINE_HAZE, 1.0) * solid)))
        for k in rows:
            rows[k].append(np.concatenate(cells[k], axis=1))
    return {k: np.concatenate(v, axis=0) for k, v in rows.items()}


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    out_dir = Path(sys.argv[sys.argv.index("--preview") + 1]) if "--preview" in sys.argv else None
    for kind in manifests("debris"):
        sheets = build(kind)
        name = kind["id"]
        Image.fromarray(sheets["rgba"]).save(OUT / f"{name}.png", optimize=True)
        for k in ("normal", "occlusion", "haze"):
            Image.fromarray(sheets[k]).save(OUT / f"{name}_{k}.png", optimize=True)
        print(f"wrote assets/images/debris/{name}.png and its normal, occlusion and haze maps")
        if out_dir:
            out_dir.mkdir(parents=True, exist_ok=True)
            for k in ("rgba", "normal"):
                im = Image.fromarray(sheets[k])
                im.resize((im.width * 8, im.height * 8), Image.NEAREST).save(out_dir / f"{name}_{k}.png")


if __name__ == "__main__":
    main()
