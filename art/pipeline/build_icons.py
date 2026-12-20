"""Snaps the buttons' painted icons to their pixel grid and the palette.

    python art/pipeline/build_icons.py [--preview <dir>]

Each icon in `ICONS` is a painting in `art/source/` drawn on a loose grid
(generated art, its grid not quite even), its art filling `box` (left, top,
right, bottom) split into `size` art pixels. Every art pixel takes the
median color of its cell's middle (`CORE` of it, away from the blurred
seams), is clear if most of that is clear, and is locked to the palette's
nearest color in its `families` (the can is warm: snapping it to every
color speckles its orange with the background's browns and pinks). Written
to `assets/images/icons/<name>.png`, one art pixel per pixel: the game
scales it up by whole physical pixels. Rerun it after changing an
icon's source; never edit the output. The tool bar's icons
(`tool_*`) are drawn on their grid already (`art/source/draw_icons.py`),
so they come through as drawn.
"""

import json
import re
import sys
from pathlib import Path

import numpy as np
from PIL import Image

from lighting import PALETTE as OUT_JSON, load_palette

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "assets/images/icons"

# Every family: the drawn icons are on the palette already.
FAMILIES = ("wood", "stone", "moss", "glow", "rose", "dusk", "cream", "ink", "blush", "coral", "shell", "chitin")

# name: (source, box in source pixels, size in art pixels, palette families)
ICONS = {
    "watering_can": (
        "watering_can.png",
        (414, 299, 1094, 732),
        (48, 31),
        ("shell", "glow", "cream", "chitin", "moss"),
    ),
    # The mister held under the finger, drawn on its grid by
    # `art/source/draw_mister.py`.
    "mister": ("mister.png", (0, 0, 25, 38), (25, 38), FAMILIES),
    # The tool bar's icons, drawn on their grid by `art/source/draw_icons.py`.
    **{
        f"tool_{name}": (f"icon_{name}.png", (0, 0, 20, 20), (20, 20), FAMILIES)
        for name in ("plant", "water", "paint", "feed", "rake", "shears", "mist", "move")
    },
    # The Terrain tool's swatch: moss, sand and pebbles, in the ground's own
    # colors.
    "tool_terrain": ("icon_terrain.png", (0, 0, 20, 20), (20, 20), FAMILIES + ("turf", "dirt", "rock", "pebble")),
}
CORE = 0.5


def snap_icon(src: np.ndarray, box: tuple[int, int, int, int], size: tuple[int, int]) -> np.ndarray:
    left, top, right, bottom = box
    w, h = size
    cw, ch = (right - left) / w, (bottom - top) / h
    out = np.zeros((h, w, 4), np.uint8)
    for j in range(h):
        for i in range(w):
            cx, cy = left + (i + 0.5) * cw, top + (j + 0.5) * ch
            hx, hy = cw * CORE / 2, ch * CORE / 2
            cell = src[int(cy - hy) : int(cy + hy) + 1, int(cx - hx) : int(cx + hx) + 1].reshape(-1, 4)
            solid = cell[cell[:, 3] >= 128]
            if len(solid) * 2 < len(cell):
                continue
            out[j, i, :3] = np.median(solid[:, :3], axis=0)
            out[j, i, 3] = 255
    return out


def lock(img: np.ndarray, palette: np.ndarray) -> np.ndarray:
    rgb = img[..., :3].reshape(-1, 3).astype(float)
    nearest = ((rgb[:, None, :] - palette[None].astype(float)) ** 2).sum(-1).argmin(1)
    out = img.copy()
    out[..., :3] = palette[nearest].reshape(img.shape[:2] + (3,))
    out[img[..., 3] == 0] = 0
    return out


def main() -> None:
    preview = Path(sys.argv[sys.argv.index("--preview") + 1]) if "--preview" in sys.argv else None
    palette = load_palette().astype(np.uint8)
    names = [re.sub(r"\d", "", c["name"]) for c in json.loads(OUT_JSON.read_text())["colors"]]
    OUT.mkdir(parents=True, exist_ok=True)
    for name, (source, box, size, families) in ICONS.items():
        src = np.asarray(Image.open(ROOT / "art/source" / source).convert("RGBA"))
        allowed = palette[[i for i, n in enumerate(names) if n in families]]
        icon = lock(snap_icon(src, box, size), allowed)
        Image.fromarray(icon).save(OUT / f"{name}.png")
        if preview:
            preview.mkdir(parents=True, exist_ok=True)
            big = Image.fromarray(icon).resize((size[0] * 12, size[1] * 12), Image.NEAREST)
            big.save(preview / f"{name}_x12.png")
        print(f"{name}: {size[0]} x {size[1]}")


if __name__ == "__main__":
    main()
