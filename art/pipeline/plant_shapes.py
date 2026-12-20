"""What the plant drawing scripts share: cutting parts of a plant away,
growing it out from its foot, bites and overgrowth.

A plant's script (`art/source/draw_<plant>.py`) draws its stages its own way,
then makes the rest from them with a `PlantShapes`: its canvas, its foot, its
outline color, its bite `sites`, and `owners`, which says which part (a frond,
a leaf, or "base") each pixel belongs to. With those it can cut parts off
cleanly (`cut`, `without`), grow parts out along the plant (`spreading`),
take bites (`carve`, `bitten`) and dry out its old parts (`overgrowth`).

    shapes = PlantShapes(size=(W, H), foot=FOOT, outline="fern0", sites=SITES,
                         crumb=CRUMB, owners=owners)
    stages[f"grown_bitten_{l}_{r}"] = shapes.bitten(grown, l, r)
"""

from __future__ import annotations

import heapq
from dataclasses import dataclass
from typing import Callable

import numpy as np

from content import bitten_looks
from overgrowth import creeping, dried, rgb, safe

Circle = tuple[float, float, float]
SIDES = ((1, 0), (-1, 0), (0, 1), (0, -1))


def ease(t: float) -> float:
    """Smoothstep, clamped."""
    t = min(1.0, max(0.0, t))
    return t * t * (3 - 2 * t)


def ease_in(t: float) -> float:
    """Starts gently and keeps its pace to the end, so nothing finishes
    early and holds."""
    t = min(1.0, max(0.0, t))
    return t * t * (2 - t)


def lerp(a: float, b: float, t: float) -> float:
    return a + (b - a) * t


def inside(poly, x: float, y: float) -> bool:
    """Whether (x, y) is inside the polygon [poly] (even-odd)."""
    hit = False
    for (x1, y1), (x2, y2) in zip(poly, poly[1:] + poly[:1]):
        if (y1 > y) != (y2 > y) and x < x1 + (y - y1) * (x2 - x1) / (y2 - y1):
            hit = not hit
    return hit


def pieces(solid: np.ndarray) -> list[list[tuple[int, int]]]:
    """The pixels of [solid] in pieces, each joined side to side or corner
    to corner."""
    h, w = solid.shape
    seen = np.zeros_like(solid)
    out = []
    for y0, x0 in zip(*np.nonzero(solid)):
        if seen[y0, x0]:
            continue
        seen[y0, x0] = True
        stack, piece = [(y0, x0)], []
        while stack:
            y, x = stack.pop()
            piece.append((y, x))
            for dy in (-1, 0, 1):
                for dx in (-1, 0, 1):
                    ny, nx = y + dy, x + dx
                    if 0 <= ny < h and 0 <= nx < w and solid[ny, nx] and not seen[ny, nx]:
                        seen[ny, nx] = True
                        stack.append((ny, nx))
        out.append(piece)
    return out


def along(img: np.ndarray, foot: tuple[int, int]) -> np.ndarray:
    """How far each opaque pixel of [img] is from the foot through the
    plant's own pixels (a stem's, then a frond's or leaf's, length), inf
    where clear or cut off from it."""
    h, w = img.shape[:2]
    solid = img[..., 3] > 0
    dist = np.full((h, w), np.inf)
    queue: list[tuple[float, int, int]] = []
    for y in range(foot[1] - 3, h):
        for x in range(foot[0] - 4, foot[0] + 5):
            if solid[y, x]:
                dist[y, x] = 0
                queue.append((0.0, x, y))
    heapq.heapify(queue)
    while queue:
        d, x, y = heapq.heappop(queue)
        if d > dist[y, x]:
            continue
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1), (1, 1), (1, -1), (-1, 1), (-1, -1)):
            nx, ny = x + dx, y + dy
            step = 1.414 if dx and dy else 1.0
            if 0 <= nx < w and 0 <= ny < h and solid[ny, nx] and dist[ny, nx] > d + step:
                dist[ny, nx] = d + step
                heapq.heappush(queue, (d + step, nx, ny))
    return dist


@dataclass(frozen=True)
class PlantShapes:
    """One plant's cutting, growing and biting, on its own canvas.

    [outline] is the palette name its cuts are outlined in; [sites] its bite
    sites, each a list of circles on its left side (mirrored for the right);
    [crumb] the size under which a piece cut off from the plant goes too;
    [owners] gives each pixel of an image its part's name ("base" for none,
    "" where clear); [cut_crumbs] says whether [cut] also clears pieces of
    [crumb] pixels or fewer left anywhere.
    """

    size: tuple[int, int]
    foot: tuple[int, int]
    outline: str
    owners: Callable[[np.ndarray], np.ndarray]
    sites: list[list[Circle]]
    crumb: int
    manifest: dict
    cut_crumbs: bool = False

    @property
    def ink(self) -> np.ndarray:
        return rgb(self.outline)

    def along(self, img: np.ndarray) -> np.ndarray:
        return along(img, self.foot)

    def cut(self, img: np.ndarray, gone: np.ndarray) -> np.ndarray:
        """[img] with the pixels [gone] cleared, the new edges outlined, and
        any outline left by the cut touching nothing but outline cleared
        (only near the cut: the base's own shade may be outline too)."""
        img = img.copy()
        img[gone] = 0
        h, w = img.shape[:2]
        ink = np.append(self.ink, 255).astype(np.uint8)
        edge = [
            (x, y)
            for y, x in zip(*np.nonzero(img[..., 3]))
            if any(0 <= nx < w and 0 <= ny < h and gone[ny, nx] for nx, ny in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)))
        ]
        for x, y in edge:
            img[y, x] = ink
        near_cut = np.zeros_like(gone)
        for dy in range(-2, 3):
            for dx in range(-2, 3):
                near_cut |= np.roll(np.roll(gone, dy, 0), dx, 1)
        dark = (img[..., :3] == self.ink).all(-1) & (img[..., 3] > 0) & near_cut
        for _ in range(2):
            for y, x in zip(*np.nonzero(dark)):
                near = img[max(0, y - 1) : y + 2, max(0, x - 1) : x + 2]
                filled = (near[..., 3] > 0) & ~(near[..., :3] == self.ink).all(-1)
                if not filled.any():
                    img[y, x] = 0
                    dark[y, x] = False
        if self.cut_crumbs:
            for crumb in pieces(img[..., 3] > 0):
                if len(crumb) <= self.crumb:
                    for y, x in crumb:
                        img[y, x] = 0
        return img

    def without(self, img: np.ndarray, names: set[str]) -> np.ndarray:
        """[img] with the parts [names] gone ([cut])."""
        return self.cut(img, np.isin(self.owners(img), list(names)))

    def spreading(self, img: np.ndarray, new: np.ndarray, share: dict[str, float]) -> np.ndarray:
        """[img] with only part of its pixels [new] grown, out from the foot
        along the plant ([along]): each owner's up to [share] of the way from
        the nearest of them to the furthest (by owner, 0 for none), so an
        owner whose share is never under the one it grows from stays joined
        to it; its growing tip outlined."""
        own = self.owners(img)
        dist = self.along(img)
        reached = dist[new & np.isfinite(dist)]
        near, far = reached.min(), reached.max()
        gone = new & ~np.isfinite(dist)
        for name in set(own[new]):
            reach = near - 1 + (far - near + 1) * ease(share.get(name, 0.0))
            gone |= new & (own == name) & (dist > reach)
        return self.cut(img, gone)

    def carve(self, img: np.ndarray, circles: list[Circle]) -> np.ndarray:
        """[img] with [circles] bitten out of it: every pixel whose middle is
        in one goes, then any left hanging by fewer than two sides and any
        crumb cut off from the plant, and the cut's edge is outlined, so it
        reads as a notch."""
        h, w = img.shape[:2]
        out = img.copy()
        solid = out[..., 3] > 0
        ys, xs = np.mgrid[0:h, 0:w]
        gone = np.zeros_like(solid)
        for cx, cy, r in circles:
            gone |= (xs + 0.5 - cx) ** 2 + (ys + 0.5 - cy) ** 2 <= r * r
        gone &= solid
        solid &= ~gone
        while True:
            n = sum(np.roll(solid, s, a) for s, a in ((1, 0), (-1, 0), (1, 1), (-1, 1)))
            lone = solid & (n < 2)
            if not lone.any():
                break
            solid &= ~lone
            gone |= lone
        whole = pieces(img[..., 3] > 0)
        for piece in pieces(solid):
            if len(piece) < self.crumb and not any(len(p) == len(piece) and set(p) == set(piece) for p in whole):
                for y, x in piece:
                    solid[y, x] = False
                    gone[y, x] = True
        out[~solid] = 0
        near = np.zeros_like(gone)
        for s, a in ((1, 0), (-1, 0), (1, 1), (-1, 1)):
            near |= np.roll(gone, s, a)
        out[solid & near, :3] = self.ink
        return out

    def bite_circles(self, left: int, right: int) -> list[Circle]:
        """The circles of its first [left] bites from its left side and
        [right] from its right ([sites], mirrored)."""
        w = self.size[0]
        circles = [c for site in self.sites[:left] for c in site]
        circles += [(w - x, y, r) for site in self.sites[:right] for x, y, r in site]
        return circles

    def bitten(self, grown: np.ndarray, left: int, right: int) -> np.ndarray:
        """The grown plant with [left] bites taken from its left side and
        [right] from its right."""
        return self.carve(grown, self.bite_circles(left, right))

    def bitten_looks(self, grown: np.ndarray) -> dict[str, np.ndarray]:
        """Every bitten look its manifest lists, `grown_bitten_<l>_<r>`."""
        return {f"grown_bitten_{l}_{r}": self.bitten(grown, l, r) for l, r in bitten_looks(self.manifest)}

    def overgrowth(self, grown: np.ndarray) -> dict[str, np.ndarray]:
        """Its overgrowth (the manifest's `overgrowth`, `overgrowth.py`):
        each piece, a part of the grown plant, browned and drying in from its
        tip, `grown_over_<piece>_<k>`, k of its `frames`, only where every
        bitten look still has it."""
        over = self.manifest.get("overgrowth")
        if not over:
            return {}
        own, dist = self.owners(grown), self.along(grown)
        keep = safe(grown, [self.bitten(grown, l, r) for l, r in bitten_looks(self.manifest)])
        out = {}
        for piece in over["pieces"]:
            name = piece["name"]
            looks = creeping(dried(grown, (own == name) & keep, self.outline), dist, over["frames"])
            for k, look in enumerate(looks, 1):
                out[f"grown_over_{name}_{k}"] = look
        return out
