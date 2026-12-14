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

First it writes each overgrowing plant's clippings (`clippings`), after
v1's: a sawn-off piece lies on the moss as itself, so the debris kind
`<plant>_clipping` has a look per piece of its `overgrowth`, each its
whole dried overlay (`<last>_over_<piece>_<frames>.png`) as it was on the
plant, its crumbs dropped and its outline closed (`OUTLINE`) where it met
the plant, on one canvas: `art/source/debris_<plant>_clipping.png` and its
manifest, `assets/content/debris/<plant>_clipping.json` (generated: its
`from` is where each look's middle was on the plant's canvas, so it falls
from there).
Rerun after `draw_debris.py`, `build_plants.py`, or a plant's overgrowth.
"""

from __future__ import annotations

import json
import re
import sys
from pathlib import Path

import numpy as np
from PIL import Image

sys.path.insert(0, str(Path(__file__).parent))
from build_plants import OUTLINE_HAZE, encode, encode_gray, load, palette_names  # noqa: E402
from content import CONTENT, manifests  # noqa: E402
from scipy import ndimage  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / "art/source"
OUT = ROOT / "assets/images/debris"

# How far a piece's top turns toward the viewer (0: straight up) and its
# hump: how far its ends turn out sideways and its near and far edges
# toward and away from the viewer. Gentle: it's painted lit already.
UP, HUMP = 0.55, (0.35, 0.25)
RESPONSE, OUTLINE_RESPONSE = 0.6, 0.3


# A clipping's outline, closed where it met the plant; its smallest crumb kept.
OUTLINE, CRUMB = "bark3", 4


def clipping(piece: np.ndarray, names: np.ndarray) -> np.ndarray:
    """[piece] (RGBA, on its plant's canvas) as it lies cut off: crumbs
    under [CRUMB] pixels dropped, and an [OUTLINE] pixel added round it
    wherever its edge isn't outline already (it met the plant there)."""
    out = piece.copy()
    solid = out[..., 3] > 0
    labels, n = ndimage.label(solid, structure=np.ones((3, 3)))
    sizes = ndimage.sum(solid, labels, range(1, n + 1))
    for i, size in enumerate(sizes, 1):
        if size < CRUMB:
            out[labels == i] = 0
    solid = out[..., 3] > 0
    inner = solid & (names != OUTLINE)
    near = np.zeros_like(solid)
    for dy, dx in ((-1, 0), (1, 0), (0, -1), (0, 1)):
        near |= np.roll(np.roll(inner, dy, 0), dx, 1)
    ring = near & ~solid
    line = next(rgb for rgb, name in palette_names().items() if name == OUTLINE)
    out[ring] = (*line, 255)
    return out


def clippings() -> None:
    """Writes each overgrowing plant's clipping kind: its source sheet and
    manifest (see the module's doc)."""
    for plant in manifests("plants"):
        over = plant.get("overgrowth")
        if not over:
            continue
        stem = plant["stages"][-1]["source"].rsplit(".", 1)[0]
        cut = []
        for p in over["pieces"]:
            path = SOURCE / f"{stem}_over_{p['name']}_{over['frames']}.png"
            rgba, names = load(path)
            # A pixel's margin all round for the outline.
            rgba = np.pad(rgba, ((1, 1), (1, 1), (0, 0)))
            names = np.pad(names, 1, constant_values="")
            piece = clipping(rgba, names)
            ys, xs = np.nonzero(piece[..., 3])
            box = (xs.min(), ys.min(), xs.max() + 1, ys.max() + 1)
            cut.append((piece[box[1] : box[3], box[0] : box[2]], box))
        w = max(c.shape[1] for c, _ in cut)
        h = max(c.shape[0] for c, _ in cut)
        sheet = np.zeros((h, w * len(cut), 4), np.uint8)
        froms = []
        for i, (c, (x0, y0, _, _)) in enumerate(cut):
            ox, oy = (w - c.shape[1]) // 2, (h - c.shape[0]) // 2
            sheet[oy : oy + c.shape[0], i * w + ox : i * w + ox + c.shape[1]] = c
            # Its canvas's middle, on the plant's canvas (less the margin).
            froms.append([int(x0 - ox + w // 2 - 1), int(y0 - oy + h // 2 - 1)])
        kind = f"{plant['id']}_clipping"
        Image.fromarray(sheet).save(SOURCE / f"debris_{kind}.png", optimize=True)
        manifest = {
            "id": kind,
            "name": f"{plant['name']} clipping",
            "about": (
                "Generated by art/pipeline/build_debris.py: a piece of the "
                f"{plant['name'].lower()}'s overgrowth sawn off, lying on the moss as it "
                "was on the plant, a look per piece; from is where each look's "
                "middle was on the plant's canvas."
            ),
            "size": [w, h],
            "middle": [w // 2, h // 2],
            "looks": len(cut),
            "outline": OUTLINE,
            "fall": "flutter",
            "from": froms,
        }
        text = json.dumps(manifest, indent=2)
        # Short lists on one line, as the hand-written manifests have them.
        text = re.sub(r"\[\s*(-?\d+),\s*(-?\d+)\s*\]", r"[\1, \2]", text)
        (CONTENT / "debris" / f"{kind}.json").write_text(text + "\n")
        print(f"wrote art/source/debris_{kind}.png and its manifest")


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
    clippings()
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
