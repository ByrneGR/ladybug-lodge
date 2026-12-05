"""The parts sheet: how a sprite's shapes are told to the pipeline.

Beside each critter's source sheet is a parts sheet of the same size
(`<name>_parts.png`, named in its manifest's `parts`), painted in these key
colors, one per pixel the sprite covers. The pipeline shapes each part from
it (never from the sprite's colors), so any body plan works without code:

- dome (red): a rounded solid, its top facing up and its sides out; each
  patch of it is its own dome (a body, a shell, a segment);
- round_dome (orange): a rounder, smaller-topped dome (a head);
- small_dome (yellow): a tiny dome (an antenna's bead, a small segment);
- flat (green): legs, stalks, an underside: flat, facing the viewer, dim;
- wing (blue): a thin membrane facing the viewer tipped up, bright;
- outline (black): takes the facing of the part it borders, responds little.

Paint a key at half brightness (dark red, dark orange...) to mark a pixel of
that part as a mark (a spot, an eye, a mouth): it keeps its part's shape but
takes little light and no haze, so it stays dark. Patches of different keys
are separate shapes even where they touch, so alternate dome and small_dome
along a segmented body.
"""

from __future__ import annotations

import numpy as np

PARTS = ["clear", "dome", "round_dome", "small_dome", "flat", "wing", "outline"]
KEYS = {
    (255, 0, 0): "dome",
    (255, 128, 0): "round_dome",
    (255, 255, 0): "small_dome",
    (0, 255, 0): "flat",
    (0, 0, 255): "wing",
    (0, 0, 0): "outline",
}
DOMES = ("dome", "round_dome", "small_dome")


def read(rgba: np.ndarray) -> tuple[np.ndarray, np.ndarray]:
    """Each pixel's part (an index into PARTS) and whether it's a mark, from
    a parts sheet's RGBA. Exits naming the pixel if a key isn't known."""
    h, w = rgba.shape[:2]
    part = np.zeros((h, w), int)
    mark = np.zeros((h, w), bool)
    for y in range(h):
        for x in range(w):
            r, g, b, a = (int(v) for v in rgba[y, x])
            if a == 0:
                continue
            key = (r, g, b)
            if key in KEYS:
                part[y, x] = PARTS.index(KEYS[key])
                continue
            full = tuple(min(255, v * 2) for v in key)
            if full not in KEYS or full == (0, 0, 0):
                raise SystemExit(f"parts sheet: unknown key {key} at ({x}, {y})")
            part[y, x] = PARTS.index(KEYS[full])
            mark[y, x] = True
    return part, mark


def write(part: np.ndarray, mark: np.ndarray) -> np.ndarray:
    """A parts sheet's RGBA for [part] and [mark]."""
    colors = {v: k for k, v in KEYS.items()}
    out = np.zeros(part.shape + (4,), np.uint8)
    for (y, x), p in np.ndenumerate(part):
        if p == 0:
            continue
        rgb = colors[PARTS[p]]
        if mark[y, x]:
            rgb = tuple((v + 1) // 2 for v in rgb)
        out[y, x] = (*rgb, 255)
    return out
