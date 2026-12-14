"""Draws the trampoline, the jar's first thing, from data, on the palette.

    python art/source/draw_trampoline.py

A bug-sized trampoline made from the garden: a leaf stretched over a hoop
padded with petals (`RIM`), seen in the jar's 3/4 view so its top is a wide oval,
on four short twig legs with a dandelion-fluff pompom at each foot. Lit
from the upper left like everything else. Its frames, side by side, are
the manifest's (`assets/content/things/trampoline.json`): `rest`, and
`sag`, the leaf pressed down in its middle as a bug lands.

Writes `art/source/thing_trampoline.png` and, laid out the same, its parts
(`thing_trampoline_parts.png`: each pixel's part, `PARTS`, as a gray level),
which `art/pipeline/build_things.py` turns into its maps. Rerun both after
changing it.
"""

from __future__ import annotations

import json
import math
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
PAL = {c["name"]: c["hex"] for c in json.load(open(ROOT / "art/palette/palette.json"))["colors"]}
MANIFEST = json.load(open(ROOT / "assets/content/things/trampoline.json"))
W, H = MANIFEST["size"]

# Each pixel's part, for the maps: none, the leaf's top, the twig rim, the
# padded edge under the rim, a leg, a pompom, the outline.
PARTS = ["none", "top", "rim", "skirt", "leg", "pom", "outline"]

# The top: an oval centered at (CX, CY), RX by RY; the rim is its outer
# band (from RIM of the way out); the skirt hangs SKIRT rows under it.
CX, CY, RX, RY = 26.0, 9.0, 22.0, 6.5
RIM, SKIRT = 0.8, 3

# The legs' columns (two pixels wide) and the rows their feet stand on:
# the back pair higher up the canvas, as they're further back.
FRONT_LEGS, FRONT_FOOT = (10, 40), 20
BACK_LEGS, BACK_FOOT = (15, 35), 17

# How far into the oval the sag reaches (a share of its radius).
SAG = 0.55

# The build frames (`build0` to `build3`, the manifest's `build.frames`),
# and how far across the leaf is stretched in the last (a share of its
# radius from its middle: past it, the leaf's still rolled up).
BUILD = ["build0", "build1", "build2", "build3"]
HALF = 0.1

# The makings, in a pile where it'll stand: twigs (from, to, row) and a
# rolled leaf and petals on them, as (x, y, color) runs.
TWIGS = [(9, 30, 21), (14, 37, 19), (20, 42, 22), (12, 26, 17)]
ROLL = [(29, 16, 8, "fern3", "fern4", "fern5")]
PETALS = [(36, 18), (39, 19), (8, 19)]


def pile(put) -> None:
    """The trampoline's makings in a pile: twigs laid across each other, a
    rolled leaf and a few petals on top."""
    for x0, x1, y in TWIGS:
        for x in range(x0, x1):
            put(x, y, "bark7", "leg")
            put(x, y + 1, "bark4", "leg")
        put(x1 - 1, y, "bark9", "leg")
    for x0, y, w, dark, mid, lit in ROLL:
        for x in range(x0, x0 + w):
            put(x, y - 1, lit, "top")
            put(x, y, mid, "top")
            put(x, y + 1, dark, "top")
        put(x0 - 1, y, mid, "top")
        put(x0 + w, y, dark, "top")
    for x, y in PETALS:
        for dx, dy, name in ((0, 0, "rose8"), (1, 0, "rose6"), (0, 1, "rose6"), (1, 1, "rose3")):
            put(x + dx, y + dy, name, "rim")


def oval(x: int, y: int) -> float:
    """How far pixel (x, y)'s middle is out from the top's middle, 1 on
    its edge."""
    return math.hypot((x + 0.5 - CX) / RX, (y + 0.5 - CY) / RY)


def draw(sag: bool, build: int | None = None) -> tuple[list[list[str]], list[list[str]]]:
    """One frame: each pixel's palette name ("" clear) and its part. With
    [build], a stage of the carpenter ant building it (`BUILD`): 0 its
    makings in a pile, 1 its legs up, 2 its hoop on them, 3 the leaf half
    stretched over it."""
    color = [["" for _ in range(W)] for _ in range(H)]
    part = [["none" for _ in range(W)] for _ in range(H)]

    def put(x: int, y: int, name: str, what: str) -> None:
        if 0 <= x < W and 0 <= y < H:
            color[y][x] = name
            part[y][x] = what

    def leg(x: int, top: int, foot: int) -> None:
        for y in range(top, foot):
            put(x, y, "bark7", "leg")
            put(x + 1, y, "bark4", "leg")
        # A dandelion-fluff pompom round the foot.
        for dx, dy, name in [
            (0, 0, "cream3"), (1, 0, "cream2"),
            (-1, 1, "cream2"), (0, 1, "cream2"), (1, 1, "cream2"), (2, 1, "cream1"),
            (0, 2, "cream1"), (1, 2, "cream1"),
        ]:
            put(x + dx, foot + dy, name, "pom")

    if build == 0:
        pile(put)
        return outlined(color, part)

    # The back legs first: the drum covers their tops.
    for x in BACK_LEGS:
        leg(x, int(CY), BACK_FOOT)
    if build == 1:
        for x in FRONT_LEGS:
            leg(x, int(CY + RY) + 1, FRONT_FOOT)
        return outlined(color, part)

    # The skirt: the padded hoop's side, under its front.
    for y in range(H):
        for x in range(W):
            if oval(x, y) > 1 and oval(x, y - SKIRT) <= 1 and y > CY:
                put(x, y, "rose3" if y - CY > RY + 1.5 else "rose5", "skirt")

    # The top: the leaf, lit toward the upper left, in its petal-padded rim.
    for y in range(H):
        for x in range(W):
            r = oval(x, y)
            if r > 1:
                continue
            if build is not None and r <= RIM and (build < 3 or x + 0.5 > CX + RX * HALF):
                continue
            if r > RIM:
                lit = (x + 0.5 - CX) / RX + (y + 0.5 - CY) / RY < -0.2
                put(x, y, "rose8" if lit else "rose6", "rim")
                continue
            u, v = (x + 0.5 - CX) / RX, (y + 0.5 - CY) / RY
            light = -(u * 0.6 + v * 0.8)
            name = "fern5" if light > 0.45 else "fern4" if light > 0.0 else "fern3"
            if sag and r < SAG:
                # Pressed down: a step into shade.
                name = {"fern5": "fern4", "fern4": "fern3", "fern3": "fern2"}[name]
            put(x, y, name, "top")

    # The midrib along it; the sag bends it down a row in the middle.
    for x in range(int(CX - RX * 0.78), int(CX + RX * 0.78)):
        if build is not None and (build < 3 or x + 0.5 > CX + RX * HALF):
            continue
        y = int(CY) + (1 if sag and abs(x + 0.5 - CX) < RX * SAG * 0.8 else 0)
        put(x, y, "fern5", "top")

    # Half on, the rest of the leaf is rolled up at its edge.
    if build == 3:
        x = int(CX + RX * HALF)
        for y in range(H):
            if oval(x, y) <= RIM:
                put(x, y, "fern5" if y < CY else "fern3", "top")
                put(x + 1, y, "fern2", "top")

    # The front legs, from under the skirt down to their pompoms.
    for x in FRONT_LEGS:
        top = next(y for y in range(int(CY), H) if part[y][x] in ("none",) and y > CY + RY)
        leg(x, top, FRONT_FOOT)

    return outlined(color, part)


def outlined(color: list[list[str]], part: list[list[str]]) -> tuple[list[list[str]], list[list[str]]]:
    """[color] and [part] with an outline all round, in the bark's darkest."""
    def put(x: int, y: int, name: str, what: str) -> None:
        color[y][x] = name
        part[y][x] = what

    solid = [[color[y][x] != "" for x in range(W)] for y in range(H)]
    for y in range(H):
        for x in range(W):
            if solid[y][x]:
                continue
            if any(
                0 <= x + dx < W and 0 <= y + dy < H and solid[y + dy][x + dx]
                for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))
            ):
                put(x, y, "bark2", "outline")
    return color, part


def main() -> None:
    frames = MANIFEST["frames"]
    sheet = Image.new("RGBA", (W * len(frames), H), (0, 0, 0, 0))
    parts = Image.new("L", (W * len(frames), H), 0)
    for i, frame in enumerate(frames):
        build = BUILD.index(frame) if frame in BUILD else None
        color, part = draw(sag=frame == "sag", build=build)
        for y in range(H):
            for x in range(W):
                if color[y][x]:
                    hexa = PAL[color[y][x]].lstrip("#")
                    sheet.putpixel((i * W + x, y), tuple(int(hexa[k : k + 2], 16) for k in (0, 2, 4)) + (255,))
                parts.putpixel((i * W + x, y), PARTS.index(part[y][x]) * 40)
    sheet.save(ROOT / "art/source/thing_trampoline.png")
    parts.save(ROOT / "art/source/thing_trampoline_parts.png")
    print("wrote art/source/thing_trampoline.png and its parts")


if __name__ == "__main__":
    main()
