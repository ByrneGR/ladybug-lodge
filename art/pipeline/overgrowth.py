"""Overgrowth, after v1's: a grown plant's old fronds or leaves dry out
now and then, to be sawn off with the shears (`PlantOvergrowth` in
`lib/world/plants.dart`; the manifest's `overgrowth`).

Each piece is one of the grown plant's own fronds or leaves, browned in
place: an overlay of just its pixels in the dried fern's tans and barks
(`DRY`, by how light each pixel was, so its painted light and veins still
read), drawn over the plant. It dries from its tip in toward the plant
(`creeping`), `frames` overlays a piece (`<last>_over_<piece>_<k>`, k of
`frames` of the way, the last whole). A piece never covers a bite: it
keeps only the pixels every bitten look still has (`safe`), so a notch
shows through it.

The draw scripts (`draw_fern.py`, `draw_fittonia.py`) find each piece's
pixels with their own `owners` and its distance from the foot with their
own `along`, then call these. `build_plants.py` lights each overlay as
part of the grown plant (`content.plant_looks`' `under`), so it takes the
plant's own shape.
"""

from __future__ import annotations

import json
from pathlib import Path

import numpy as np

ROOT = Path(__file__).resolve().parents[2]
PAL = {c["name"]: c["hex"] for c in json.load(open(ROOT / "art/palette/palette.json"))["colors"]}

# A dried frond or leaf: its outline, then darkest to palest.
DRY = ["bark3", "dirt0", "dirt1", "dirt2", "dirt3", "dirt4", "dirt5"]


def rgb(name: str) -> np.ndarray:
    h = PAL[name]
    return np.array([int(h[i : i + 2], 16) for i in (1, 3, 5)], np.uint8)


def luma(c: np.ndarray) -> np.ndarray:
    c = c.astype(float)
    return 0.299 * c[..., 0] + 0.587 * c[..., 1] + 0.114 * c[..., 2]


def safe(grown: np.ndarray, bitten: list[np.ndarray]) -> np.ndarray:
    """Where [grown] and every look in [bitten] are opaque: a piece keeps
    only these, so it never covers a bite."""
    keep = grown[..., 3] > 0
    for look in bitten:
        keep &= look[..., 3] > 0
    return keep


def dried(grown: np.ndarray, mask: np.ndarray, outline: str) -> np.ndarray:
    """The pixels [mask] of [grown] browned, on a clear canvas: its
    [outline] color stays line art (`DRY[0]`); every other color takes the
    dry shade as light as it was among the plant's colors (`DRY[1:]`)."""
    out = np.zeros_like(grown)
    line = (grown[..., :3] == rgb(outline)).all(-1)
    colors = grown[(grown[..., 3] > 0) & ~line][:, :3]
    lo, hi = luma(colors).min(), luma(colors).max()
    k = (luma(grown[..., :3]) - lo) / max(1.0, hi - lo)
    shade = 1 + np.clip(np.round(k * (len(DRY) - 2)), 0, len(DRY) - 2).astype(int)
    dry = np.array([rgb(n) for n in DRY])
    out[mask, :3] = dry[np.where(line, 0, shade)][mask]
    out[mask, 3] = 255
    return out


def creeping(overlay: np.ndarray, dist: np.ndarray, frames: int) -> list[np.ndarray]:
    """[overlay] drying in from its tip, [frames] looks, the last whole:
    look k shows its pixels furthest from the foot along the plant
    ([dist], the draw script's `along`), k of [frames] of the way in to
    the nearest."""
    solid = (overlay[..., 3] > 0) & np.isfinite(dist)
    near, far = dist[solid].min(), dist[solid].max()
    looks = []
    for k in range(1, frames + 1):
        reach = far - (far - near + 1) * k / frames
        look = overlay.copy()
        look[~(solid & (dist >= reach))] = 0
        looks.append(look)
    return looks


def cut_line(mask: np.ndarray, dist: np.ndarray, into: float = 4, half: float = 6) -> list[int]:
    """Where to saw [mask] off: across it [into] pixels along from where it
    joins the plant ([dist] nearest), square to the way it grows out, [half]
    pixels each way: (x1, y1, x2, y2), whole pixels."""
    ys, xs = np.nonzero(mask & np.isfinite(dist))
    d = dist[ys, xs]
    near = d.min()
    base = np.array([xs[d <= near + 1.5].mean(), ys[d <= near + 1.5].mean()])
    at_ = (d >= near + into - 1.5) & (d <= near + into + 1.5)
    mid = np.array([xs[at_].mean(), ys[at_].mean()])
    out_ = mid - base
    if np.hypot(*out_) < 0.5:
        out_ = np.array([xs.mean(), ys.mean()]) - base
    out_ /= max(1e-6, np.hypot(*out_))
    across = np.array([-out_[1], out_[0]])
    a, b = mid - across * half, mid + across * half
    return [int(round(v)) for v in (a[0], a[1], b[0], b[1])]
