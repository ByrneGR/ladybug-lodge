"""Builds the jar's visitors (the carpenter ants): their sheets and maps.

    python art/pipeline/build_visitors.py [--preview <dir>]

For each kind (a manifest in `assets/content/visitors/`), reads its source,
`art/source/visitor_<id>.png`, and its parts, `visitor_<id>_parts.png`
(drawn by `art/source/draw_carpenter_ants.py`: its `frames`, each `size`,
side by side, a row facing right then a row facing left, already on the palette:
checked here), and writes
`assets/images/visitors/<id>.png` with its maps laid out the same, in
`build_plants.py`'s formats:
- `<id>_normal.png`: each body part (gaster, thorax, head, hat, pants) a dome
  over its own oval in its frame (`DOME`), legs and the hammer round
  across, painted lit already, so the light changes it gently
  (`RESPONSE`), its outline hardly (`OUTLINE_RESPONSE`), a headlamp's lens
  not at all.
- `<id>_occlusion.png`: none.
- `<id>_haze.png`: 1, none on the outline (`build_plants.OUTLINE_HAZE`).
It also builds the ladder they climb in and out by (`art/source/ladder.png`
and its parts, drawn by `art/source/draw_ladder.py`: its frames, carried,
swinging up and leaning, beside the left side, then a row of them
mirrored, its own size) into `assets/images/visitors/ladder.png` and its maps, the same way.
Rerun after either draw script.
"""

from __future__ import annotations

import sys
from pathlib import Path

import numpy as np
from PIL import Image

sys.path.insert(0, str(Path(__file__).parent))
from build_plants import OUTLINE_HAZE, encode, encode_gray, load  # noqa: E402
from content import manifests  # noqa: E402

sys.path.insert(0, str(Path(__file__).parents[1] / "source"))
from draw_carpenter_ants import COLUMNS  # noqa: E402
from draw_ladder import FRAMES as LADDER_FRAMES, SIZE as LADDER_SIZE  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / "art/source"
OUT = ROOT / "assets/images/visitors"

PARTS = ["none", "gaster", "thorax", "head", "hat", "leg", "hammer", "mark", "outline", "pants", "lens"]
DOMES = ("gaster", "thorax", "head", "hat", "pants")
DOME, ACROSS = 0.6, 0.5
RESPONSE, OUTLINE_RESPONSE = 0.6, 0.3


def normals(part: np.ndarray) -> np.ndarray:
    """One frame's facing: each dome part a dome over its bounds (its
    marks, the eyes and mouth, on the head's), the thin parts round across."""
    h, w = part.shape
    n = np.zeros((h, w, 3))
    gy, gx = np.mgrid[0:h, 0:w].astype(float) + 0.5
    for what in DOMES:
        mask = part == PARTS.index(what)
        if what == "head":
            mask |= part == PARTS.index("mark")
        if not mask.any():
            continue
        ys, xs = np.nonzero(mask)
        cx, cy = (xs.min() + xs.max() + 1) / 2, (ys.min() + ys.max() + 1) / 2
        rx, ry = (xs.max() - xs.min() + 1) / 2, (ys.max() - ys.min() + 1) / 2
        n[mask, 0] = ((gx - cx) / rx * DOME)[mask]
        n[mask, 1] = ((gy - cy) / ry * DOME)[mask]
    for what in ("leg", "hammer"):
        mask = part == PARTS.index(what)
        for y, x in zip(*np.nonzero(mask)):
            left = x > 0 and mask[y, x - 1]
            right = x < w - 1 and mask[y, x + 1]
            n[y, x, 0] = -ACROSS if not left else ACROSS if not right else 0
    n[..., 2] = np.sqrt(np.clip(1 - n[..., 0] ** 2 - n[..., 1] ** 2, 0.05, 1))
    return n / np.linalg.norm(n, axis=2, keepdims=True)


def build(source: str, size: tuple[int, int], frames: int, rows: int = 2) -> dict[str, np.ndarray]:
    """The sheet `art/source/<source>.png` ([rows] rows of [frames] frames
    of [size]) and its maps."""
    cw, ch = size
    rgba, _ = load(SOURCE / f"{source}.png")
    part = np.asarray(Image.open(SOURCE / f"{source}_parts.png")) // 20
    if rgba.shape[:2] != (ch * rows, cw * frames) or part.shape != (ch * rows, cw * frames):
        sys.exit(f"{source}.png must be {rows} rows of {frames} frames of {cw} x {ch}")
    n = np.zeros(part.shape + (3,))
    for row in range(rows):
        for i in range(frames):
            cell = (slice(row * ch, (row + 1) * ch), slice(i * cw, (i + 1) * cw))
            n[cell] = normals(part[cell])
    solid = rgba[..., 3] > 0
    line = part == PARTS.index("outline")
    response = np.where(line, OUTLINE_RESPONSE, RESPONSE) * solid
    # A headlamp's lens is lit from inside: the room's light leaves it be.
    response[part == PARTS.index("lens")] = 0
    return {
        "rgba": rgba,
        "normal": np.asarray(encode(n, response)),
        "occlusion": np.asarray(encode_gray(np.zeros(part.shape))),
        "haze": np.asarray(encode_gray(np.where(line, OUTLINE_HAZE, 1.0) * solid)),
    }


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    out_dir = Path(sys.argv[sys.argv.index("--preview") + 1]) if "--preview" in sys.argv else None
    sources = []
    for k in manifests("visitors"):
        # Each of its four looks takes as many rows as its frames need.
        columns = min(COLUMNS, len(k["frames"]))
        rows = -(-len(k["frames"]) // columns) * 4
        sources.append((k["id"], f"visitor_{k['id']}", tuple(k["size"]), columns, rows))
    sources.append(("ladder", "ladder", LADDER_SIZE, len(LADDER_FRAMES), 2))
    for name, source, size, frames, rows in sources:
        sheets = build(source, size, frames, rows)
        Image.fromarray(sheets["rgba"]).save(OUT / f"{name}.png", optimize=True)
        for k in ("normal", "occlusion", "haze"):
            Image.fromarray(sheets[k]).save(OUT / f"{name}_{k}.png", optimize=True)
        print(f"wrote assets/images/visitors/{name}.png and its normal, occlusion and haze maps")
        if out_dir:
            out_dir.mkdir(parents=True, exist_ok=True)
            for k in ("rgba", "normal"):
                im = Image.fromarray(sheets[k])
                im.resize((im.width * 4, im.height * 4), Image.NEAREST).save(out_dir / f"{name}_{k}.png")


if __name__ == "__main__":
    main()
