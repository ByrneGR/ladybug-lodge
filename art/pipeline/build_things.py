"""Builds the jar's things (the trampoline): their sheets and maps.

    python art/pipeline/build_things.py [--preview <dir>]

For each kind (a manifest in `assets/content/things/`), reads its source,
`art/source/thing_<id>.png`, and its parts, `thing_<id>_parts.png` (drawn by
`art/source/draw_<id>.py`: its `frames`, each `size`, side by side, already
on the palette: checked here), and writes `assets/images/things/<id>.png`
with its maps laid out the same, in `build_plants.py`'s formats:
- `<id>_normal.png`: the top faces up (toward the jar's back in its 3/4
  view) with a low dome (`DOME`), the rim and legs are round twigs, the
  pompoms little balls, the skirt faces out toward the viewer. It's
  painted lit already, so the light changes it gently (`RESPONSE`), its
  outline hardly (`OUTLINE_RESPONSE`).
- `<id>_occlusion.png`: a little contact shade on the legs just under the
  drum (`UNDER`), so they read as under it.
- `<id>_haze.png`: 1, none on the outline (`build_plants.OUTLINE_HAZE`).
Rerun after its draw script.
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
OUT = ROOT / "assets/images/things"

PARTS = ["none", "top", "rim", "skirt", "leg", "pom", "outline"]
UP, DOME = 0.6, 0.3
RESPONSE, OUTLINE_RESPONSE = 0.6, 0.3
UNDER = (0.5, 3)  # shade at the legs' tops, and how many rows it fades over


def normals(part: np.ndarray) -> np.ndarray:
    h, w = part.shape
    n = np.zeros((h, w, 3))
    n[..., 2] = 1
    top = part == PARTS.index("top")
    if top.any():
        ys, xs = np.nonzero(top)
        cx, cy = (xs.min() + xs.max() + 1) / 2, (ys.min() + ys.max() + 1) / 2
        rx, ry = (xs.max() - xs.min() + 1) / 2, (ys.max() - ys.min() + 1) / 2
        gy, gx = np.mgrid[0:h, 0:w].astype(float) + 0.5
        u, v = (gx - cx) / rx * DOME, (gy - cy) / ry * DOME
        n[top, 0], n[top, 1] = u[top], (-UP + v)[top]
        rim = part == PARTS.index("rim")
        n[rim, 0], n[rim, 1] = ((gx - cx) / rx * 0.7)[rim], ((gy - cy) / ry * 0.7)[rim]
    skirt = part == PARTS.index("skirt")
    n[skirt, 1] = 0.45
    for what, across in (("leg", 0.55), ("pom", 0.5)):
        mask = part == PARTS.index(what)
        for y, x in zip(*np.nonzero(mask)):
            left = x > 0 and mask[y, x - 1]
            right = x < w - 1 and mask[y, x + 1]
            n[y, x, 0] = -across if not left else across if not right else 0
            if what == "pom":
                up = y > 0 and mask[y - 1, x]
                down = y < h - 1 and mask[y + 1, x]
                n[y, x, 1] = -across if not up else across if not down else 0
    n[..., 2] = np.sqrt(np.clip(1 - n[..., 0] ** 2 - n[..., 1] ** 2, 0.05, 1))
    return n / np.linalg.norm(n, axis=2, keepdims=True)


def occlusion(part: np.ndarray) -> np.ndarray:
    h, w = part.shape
    out = np.zeros((h, w))
    leg = part == PARTS.index("leg")
    for x in range(w):
        ys = np.nonzero(leg[:, x])[0]
        if len(ys) == 0:
            continue
        top = ys.min()
        for y in ys:
            k = (y - top) / UNDER[1]
            out[y, x] = max(0.0, UNDER[0] * (1 - k))
    return out


def build(kind: dict) -> dict[str, np.ndarray]:
    w, h = kind["size"]
    frames = len(kind["frames"])
    rgba, names = load(SOURCE / f"thing_{kind['id']}.png")
    part = np.asarray(Image.open(SOURCE / f"thing_{kind['id']}_parts.png")) // 40
    if rgba.shape[:2] != (h, w * frames) or part.shape != (h, w * frames):
        sys.exit(f"thing_{kind['id']}.png must be {frames} frames of {w} x {h}")
    solid = rgba[..., 3] > 0
    line = part == PARTS.index("outline")
    response = np.where(line, OUTLINE_RESPONSE, RESPONSE) * solid
    n = np.concatenate([normals(part[:, i * w : (i + 1) * w]) for i in range(frames)], axis=1)
    occ = np.concatenate([occlusion(part[:, i * w : (i + 1) * w]) for i in range(frames)], axis=1)
    return {
        "rgba": rgba,
        "normal": np.asarray(encode(n, response)),
        "occlusion": np.asarray(encode_gray(occ * solid)),
        "haze": np.asarray(encode_gray(np.where(line, OUTLINE_HAZE, 1.0) * solid)),
    }


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    out_dir = Path(sys.argv[sys.argv.index("--preview") + 1]) if "--preview" in sys.argv else None
    for kind in manifests("things"):
        sheets = build(kind)
        name = kind["id"]
        Image.fromarray(sheets["rgba"]).save(OUT / f"{name}.png", optimize=True)
        for k in ("normal", "occlusion", "haze"):
            Image.fromarray(sheets[k]).save(OUT / f"{name}_{k}.png", optimize=True)
        print(f"wrote assets/images/things/{name}.png and its normal, occlusion and haze maps")
        if out_dir:
            out_dir.mkdir(parents=True, exist_ok=True)
            for k in ("rgba", "normal"):
                im = Image.fromarray(sheets[k])
                im.resize((im.width * 8, im.height * 8), Image.NEAREST).save(out_dir / f"{name}_{k}.png")


if __name__ == "__main__":
    main()
