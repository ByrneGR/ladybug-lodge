"""The carpenter ants' first pass: each figure in the mockup
(`art/source/ant_pair_reference.webp`) cut from its magenta and shrunk to
its height in fine pixels, family by family, as a base for drawing by hand.

    python art/studies/ant_pair/first_pass.py [out_dir]

Each mockup pixel is put in a family (`FAMILIES`: the nearest of their
colors, or the outline where it's dark), then each fine pixel takes the
family most of its block is in (the outline if enough of it is, so lines
survive) and that family's color nearest the block's own. Writes, for each
ant, `<id>_pass.png` and `<id>_pass.txt` (a character map, `KEY`).
Nothing ships from it.
"""

from __future__ import annotations

import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[3]
PAL = {c["name"]: c["hex"] for c in json.load(open(ROOT / "art/palette/palette.json"))["colors"]}

# Each ant: its box in the mockup and its height in fine pixels.
FIGURES = {"ant_burl": ((216, 312, 620, 984), 64), "ant_chip": ((860, 78, 1167, 984), 86)}

FAMILIES = {
    "maroon": ["chitin1", "shell0", "shell1", "coral0"],
    "sage": ["sage0", "sage1", "sage2", "sage3"],
    "gold": ["bark8", "bark12", "bark13", "bark16"],
    "cream": ["cream0", "cream1", "cream2", "cream3"],
    "boot": ["wood1", "wood4", "wood8", "wood13"],
    "pink": ["coral1", "blush0", "blush1"],
}
OUTLINE = "chitin0"
# Characters for the map: a letter per color, "." clear.
KEY = {
    "chitin0": "K", "chitin1": "m", "shell0": "n", "shell1": "N", "coral0": "M",
    "sage0": "s", "sage1": "t", "sage2": "u", "sage3": "v",
    "bark8": "g", "bark12": "h", "bark13": "G", "bark16": "H",
    "cream0": "c", "cream1": "C", "cream2": "f", "cream3": "F",
    "wood1": "b", "wood4": "o", "wood8": "B", "wood13": "O",
    "coral1": "p", "blush0": "q", "blush1": "P",
}


def rgb(name: str) -> np.ndarray:
    h = PAL[name].lstrip("#")
    return np.array([int(h[i : i + 2], 16) for i in (0, 2, 4)], float)


def trace(box, height):
    im = np.asarray(Image.open(ROOT / "art/source/ant_pair_reference.webp").convert("RGB").crop(box)).astype(float)
    r, g, b = im[..., 0], im[..., 1], im[..., 2]
    clear = (r > 170) & (b > 170) & (g < 110)
    names = [n for f in FAMILIES.values() for n in f]
    fam_of = {n: f for f, ns in FAMILIES.items() for n in ns}
    cols = np.array([rgb(n) for n in names])
    near = ((im[..., None, :] - cols) ** 2).sum(-1).argmin(-1)
    lum = im @ [0.3, 0.59, 0.11]
    dark = lum < 62
    fams = list(FAMILIES)
    label = np.array([fams.index(fam_of[names[i]]) for i in near.ravel()]).reshape(near.shape)
    label[dark] = len(fams)
    label[clear] = len(fams) + 1
    h, w = im.shape[:2]
    s = h / height
    W = round(w / s)
    out = [["" for _ in range(W)] for _ in range(height)]
    for y in range(height):
        for x in range(W):
            ys = slice(int(y * s), max(int(y * s) + 1, int((y + 1) * s)))
            xs = slice(int(x * s), max(int(x * s) + 1, int((x + 1) * s)))
            lab = label[ys, xs].ravel()
            counts = np.bincount(lab, minlength=len(fams) + 2)
            if counts[-1] > lab.size * 0.55:
                continue
            if counts[len(fams)] > lab.size * 0.3:
                out[y][x] = OUTLINE
                continue
            f = int(counts[: len(fams)].argmax())
            mean = im[ys, xs].reshape(-1, 3)[lab == f].mean(0)
            options = FAMILIES[fams[f]]
            out[y][x] = min(options, key=lambda n: ((rgb(n) - mean) ** 2).sum())
    return out


def main() -> None:
    out_dir = Path(sys.argv[1]) if len(sys.argv) > 1 else ROOT / "art/studies/ant_pair"
    for who, (box, height) in FIGURES.items():
        grid = trace(box, height)
        H, W = len(grid), len(grid[0])
        img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        for y in range(H):
            for x in range(W):
                if grid[y][x]:
                    img.putpixel((x, y), tuple(int(v) for v in rgb(grid[y][x])) + (255,))
        img.save(out_dir / f"{who}_pass.png")
        (out_dir / f"{who}_pass.txt").write_text("\n".join("".join(KEY[c] if c else "." for c in row) for row in grid) + "\n")
        print(f"{who}: {W} x {H}")


if __name__ == "__main__":
    main()
