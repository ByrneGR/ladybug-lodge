"""A bite growing back, in frames: the overlays a plant's draw script
writes for each of its bites (the manifest's `bites.regrowFrames`), drawn
over its bitten look while the bite grows back, after a watering.

The leaf grows back out from where the bite left it, as the plants grow
(the fern's `spreading`): each pixel the bite took is reached by how far
it is from what's left of the plant (`reach`, through the leaf), and frame
k of `frames` shows those within k / frames of the furthest, in the plant's
own colors, its growing edge outlined in the cut's outline color, so the
notch fills in from its rim outward. An overlay is only the pixels a frame
shows that the bitten look doesn't show the same (leaf grown back, or its
outline moved), so it lies over the bitten look whatever the other side's
bites are. Like an overgrowth overlay it's lit as part of the grown plant
(`content.plant_looks`' `under`).
"""

from __future__ import annotations

from collections import deque
from typing import Callable

import numpy as np

Circle = tuple[float, float, float]

STEPS = ((1, 0), (-1, 0), (0, 1), (0, -1))


def reach(start: np.ndarray, through: np.ndarray) -> np.ndarray:
    """How many steps each pixel of [through] is from [start] (sideways and
    up and down, through [through]); -1 where it can't be reached."""
    h, w = start.shape
    dist = np.full(start.shape, -1, int)
    todo = deque()
    for y, x in zip(*np.nonzero(start)):
        dist[y, x] = 0
        todo.append((y, x))
    while todo:
        y, x = todo.popleft()
        for dy, dx in STEPS:
            ny, nx = y + dy, x + dx
            if 0 <= ny < h and 0 <= nx < w and through[ny, nx] and dist[ny, nx] < 0:
                dist[ny, nx] = dist[y, x] + 1
                todo.append((ny, nx))
    return dist


def growing_back(before: np.ndarray, after: np.ndarray, outline, frames: int) -> list[np.ndarray]:
    """[before] (bitten) growing into [after] (that bite back), frames 1 to
    `frames - 1`, each whole (not an overlay)."""
    had = before[..., 3] > 0
    grows = (after[..., 3] > 0) & ~had
    dist = reach(had, grows)
    most = max(int(dist[grows].max()) if grows.any() else 1, 1)
    out = []
    for k in range(1, frames):
        shown = had | (grows & (dist >= 0) & (dist <= most * k / frames))
        # Still to grow: next to one, a shown pixel is its growing edge.
        pending = grows & ~shown
        near = np.zeros_like(pending)
        for dy, dx in STEPS:
            near |= np.roll(pending, (dy, dx), (0, 1))
        frame = np.zeros_like(after)
        frame[shown] = after[shown]
        frame[shown & near, :3] = outline
        out.append(frame)
    return out


def regrowing(
    grown: np.ndarray,
    carve: Callable[[np.ndarray, list[Circle]], np.ndarray],
    sites: list[list[Circle]],
    frames: int,
    outline,
) -> dict[str, np.ndarray]:
    """Every overlay of [grown]'s bites growing back, `<side>_<bite>_<k>`:
    side `left` or `right`, bite from 1 (the first eaten) to
    `len(sites)`, k from 1 to `frames - 1` (0 is the bitten look itself,
    `frames` the look with that bite back). [carve] bites circles out of
    the plant as its draw script does; [outline] is its cut's color."""
    w = grown.shape[1]
    out = {}
    for side in ("left", "right"):
        def on(c: Circle) -> Circle:
            x, y, r = c
            return (x, y, r) if side == "left" else (w - x, y, r)

        for bite in range(1, len(sites) + 1):
            kept = [on(c) for site in sites[: bite - 1] for c in site]
            after = carve(grown, kept) if kept else grown
            before = carve(grown, kept + [on(c) for c in sites[bite - 1]])
            for k, frame in enumerate(growing_back(before, after, outline, frames), 1):
                adds = np.any(frame != before, axis=-1) & (frame[..., 3] > 0)
                overlay = np.zeros_like(grown)
                overlay[adds] = frame[adds]
                out[f"{side}_{bite}_{k}"] = overlay
    return out
