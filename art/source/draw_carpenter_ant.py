"""Draws the carpenter ant, the visitor who builds the jar's things, from
data, on the palette, at fine pixels.

    python art/source/draw_carpenter_ant.py

A chibi carpenter ant with the ladybug's own face (`draw_ladybug.py`'s
head and every face it makes, cut at its chin, as the baby's is), so it
reads as one of the jar's folk: its hood reshaded in a carpenter ant's
red-browns (`HOOD`; the cream face too, from its own dome, so either way
it faces its light stays on the sun's side), a yellow hard hat on top
(`HAT_DOME`, `BRIM`), elbowed antennae (`ANTENNAE`) in place of the
ladybug's, and an ant's body under it: a small thorax with a tool belt
(`THORAX`, `BELT`), a round gaster behind (`GASTER`), legs (`LEGS`) and
arms, a hammer in its front hand (`HAMMERS`). Lit from the upper left.

Its frames (`FRAMES`, the manifest's `frames`, in
`assets/content/visitors/carpenter_ant.json`): `rest` with the hammer down
at its side, a four-frame walk (`STEPS`), `raise` and `strike` (the hammer
up, then down on what it's building) and `happy` (beaming, the hammer held
up), facing right, then a row of the same facing left: drawn again
mirrored and shaded afresh, so its light stays on the sun's side.

Writes `art/source/visitor_carpenter_ant.png` and, laid out the same, its
parts (`visitor_carpenter_ant_parts.png`: each pixel's part, `PARTS`, as a
gray level); `art/pipeline/build_visitors.py` makes the maps. Rerun both
after changing it.
"""

from __future__ import annotations

import importlib.util
import json
import math
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
PAL = {c["name"]: c["hex"] for c in json.load(open(ROOT / "art/palette/palette.json"))["colors"]}
MANIFEST = json.load(open(ROOT / "assets/content/visitors/carpenter_ant.json"))
FRAMES = MANIFEST["frames"]
W, H = MANIFEST["size"]

spec = importlib.util.spec_from_file_location("draw_ladybug", ROOT / "art/source/draw_ladybug.py")
dl = importlib.util.module_from_spec(spec)
spec.loader.exec_module(dl)

# Each pixel's part, for the maps.
PARTS = ["none", "gaster", "thorax", "head", "hat", "leg", "hammer", "mark", "outline"]

LIGHT = (-0.55, -0.65, 0.52)

# Ramps, dark to light.
BODY = ["wood1", "wood4", "wood8", "wood12"]
HOOD = BODY
FACE = ["cream0", "cream1", "cream2", "cream3"]
HAT = ["bark11", "bark14", "bark15", "bark16"]
LIMB = ["wood0", "wood2", "wood5"]

# The ladybug's head rows that come with it (above its shell), and where
# the ladybug's (0, 0) sits on the canvas. Its antennae (above
# `dl.ANTENNA_ROWS`, beside the hood) are left off.
CHIN = 37
HX, HY = 26, 8

# The hard hat: a dome (center x, center y, x radius, y radius) kept above
# its brim's row, and the brim's columns, longer at the front.
HAT_DOME = (44.0, 23.0, 14.5, 7.5)
BRIM_ROW = 23
BRIM = (28, 62)

# Elbowed antennae from under the hat: root, elbow, tip, each side.
ANTENNAE = [((34, 20), (30, 11), (23, 8)), ((54, 19), (58, 10), (65, 7))]

# The body under the head: a small thorax and a round gaster behind it
# (center x, center y, x radius, y radius), and the tool belt's rows.
THORAX = (45.0, 52.5, 8.5, 6.5)
GASTER = (28.0, 53.0, 11.5, 8.5)
BELT = (55, 56)
BUCKLE = (47, 50)

# The legs: hip, knee, foot (on the ground), back to front. STEPS moves
# each foot for the walk's frames (dx, rows up).
GROUND = H - 1
LEGS = [((25, 60), (21, 63), (20, GROUND)), ((40, 57), (38, 62), (39, GROUND)), ((49, 57), (51, 62), (50, GROUND))]
STEPS = {
    "walk1": [(2, 0), (-2, 0), (2, 0)],
    "walk2": [(0, 1), (0, 0), (0, 2)],
    "walk3": [(-2, 0), (2, 0), (-2, 0)],
    "walk4": [(0, 0), (0, 2), (0, 1)],
}

# The hammer, per frame: the front arm's shoulder to its hand, the handle
# from the hand to its end, and its head across the end (how wide each
# way of the handle, how long along it).
SHOULDER = (52, 49)
HAMMERS = {
    "carry": ((58, 56), (64, 64)),
    "raise": ((63, 44), (71, 29)),
    "strike": ((62, 55), (77, 61)),
    "happy": ((61, 36), (62, 17)),
}
HEAD_HALF, HEAD_LONG = 5, 7

# Its face per frame: the ladybug's faces.
FACES = {"raise": "rest", "strike": "happy", "happy": "happy"}


def lit(nx: float, ny: float, ramp: list[str], left: bool) -> str:
    """The ramp's color for a surface facing (nx, ny) as seen, lit from the
    upper left whichever way it faces."""
    if left:
        nx = -nx
    nz = math.sqrt(max(0.0, 1 - nx * nx - ny * ny))
    d = nx * LIGHT[0] + ny * LIGHT[1] + nz * LIGHT[2]
    i = int(round((d + 0.15) / 1.15 * (len(ramp) - 1)))
    return ramp[max(0, min(len(ramp) - 1, i))]


def line(a: tuple[int, int], b: tuple[int, int]) -> list[tuple[int, int]]:
    """The pixels from [a] to [b], Bresenham's."""
    (x0, y0), (x1, y1) = a, b
    dx, dy = abs(x1 - x0), -abs(y1 - y0)
    sx, sy = (1 if x0 < x1 else -1), (1 if y0 < y1 else -1)
    err, out = dx + dy, []
    while True:
        out.append((x0, y0))
        if (x0, y0) == (x1, y1):
            return out
        e2 = 2 * err
        if e2 >= dy:
            err += dy
            x0 += sx
        if e2 <= dx:
            err += dx
            y0 += sy


def head(face: str) -> dict[tuple[int, int], tuple[str, str]]:
    """The ladybug's head with [face], without its antennae, cut at its
    chin, on the canvas: (x, y) -> (its key in `dl.KEY`, part)."""
    cells = dl.face(dl.body(), face)
    out = {}
    for (x, y), (ch, part, mark) in cells.items():
        if y > CHIN or ch in dl.SHELL_COLORS:
            continue
        if y >= 35 and x >= 29:
            continue
        if y <= dl.ANTENNA_ROWS and (x <= 12 or x >= 24):
            continue
        out[(x + HX, y + HY)] = (ch, "mark" if mark else "outline" if ch == "K" else "head")
    return out


def draw(frame: str, left: bool) -> tuple[list[list[str]], list[list[str]]]:
    """One frame: each pixel's palette name ("" clear) and its part."""
    color = [["" for _ in range(W)] for _ in range(H)]
    part = [["none" for _ in range(W)] for _ in range(H)]

    def put(x: int, y: int, name: str, what: str) -> None:
        if left:
            x = W - 1 - x
        if 0 <= x < W and 0 <= y < H:
            color[y][x] = name
            part[y][x] = what

    def oval(o, ramp, what, keep=lambda x, y: True) -> None:
        cx, cy, rx, ry = o
        for y in range(H):
            for x in range(W):
                u, v = (x + 0.5 - cx) / rx, (y + 0.5 - cy) / ry
                if u * u + v * v > 1 or not keep(x, y):
                    continue
                put(x, y, lit(u * 0.85, v * 0.85, ramp, left), what)

    def limb(points, ramp=LIMB, thick=2, what="leg") -> None:
        for a, b in zip(points, points[1:]):
            for x, y in line(a, b):
                for k in range(thick):
                    put(x + k, y, ramp[1] if k == 0 else ramp[0], what)

    walk = STEPS.get(frame, [(0, 0)] * 3)
    hand, end = HAMMERS["carry" if frame == "rest" or frame.startswith("walk") else frame]

    def hammer() -> None:
        limb([SHOULDER, hand], ramp=["wood2", "wood5"], thick=3)
        dx, dy = end[0] - hand[0], end[1] - hand[1]
        n = math.hypot(dx, dy)
        ux, uy = dx / n, dy / n
        for k, (x, y) in enumerate(line(hand, end)):
            put(x, y, "bark10", "hammer")
            put(x + 1, y, "bark7", "hammer")
        # Its head: across the handle's end, a block of gray.
        for a in range(-HEAD_HALF, HEAD_HALF + 1):
            for b in range(0, HEAD_LONG):
                x = round(end[0] + a * -uy + b * ux * 0.6 - ux * 2)
                y = round(end[1] + a * ux + b * uy * 0.6 - uy * 2)
                put(x, y, "rock10" if a < 0 else "rock8" if a < 2 else "rock5", "hammer")

    # Back to front: the far leg, the gaster, the near legs, the thorax,
    # the head, the hat; a hammer held up is behind the head.
    for i, (hip, knee, foot) in enumerate(LEGS):
        fx, up = walk[i]
        limb([hip, (knee[0] + fx // 2, knee[1] - up), (foot[0] + fx, foot[1] - up)])
        put(foot[0] + fx + 2, foot[1] - up, LIMB[2], "leg")
    oval(GASTER, BODY, "gaster")
    oval(THORAX, BODY, "thorax")
    for x in range(int(THORAX[0] - THORAX[2]), int(THORAX[0] + THORAX[2]) + 1):
        for y in range(BELT[0], BELT[1] + 1):
            if part[y][W - 1 - x if left else x] == "thorax":
                put(x, y, "bark4" if y == BELT[1] else "bark7", "thorax")
    for x in range(BUCKLE[0], BUCKLE[1] + 1):
        for y in range(BELT[0], BELT[1] + 1):
            put(x, y, "bark15", "thorax")
    # The far arm, a nub at its side.
    limb([(37, 49), (34, 55)])
    behind = frame in ("raise", "happy")
    if behind:
        hammer()

    # The ladybug's head, reshaded: its hood and face as domes over the
    # head's middle, its features (eyes, mouth, blush) as painted.
    cells = head(FACES.get(frame, "rest"))
    xs = [x for x, _ in cells]
    ys = [y for _, y in cells]
    cx, cy = (min(xs) + max(xs) + 1) / 2, (min(ys) + max(ys) + 1) / 2
    rx, ry = (max(xs) - min(xs) + 1) / 2, (max(ys) - min(ys) + 1) / 2
    for (x, y), (ch, what) in cells.items():
        u, v = (x + 0.5 - cx) / rx, (y + 0.5 - cy) / ry
        if what == "outline":
            put(x, y, "chitin0", "outline")
        elif what == "mark" or ch in "bBpOmM":
            put(x, y, dl.KEY[ch], "mark" if what == "mark" else "head")
        elif ch in "cCfF":
            put(x, y, lit(u * 0.6, v * 0.6, FACE, left), "head")
        else:
            put(x, y, lit(u * 0.9, v * 0.9, HOOD, left), "head")

    # The antennae, then the hard hat over their roots.
    for root, elbow, tip in ANTENNAE:
        limb([root, elbow, tip], ramp=["wood1", "wood4"])
        for dx, dy in ((0, 0), (1, 0), (0, 1), (1, 1)):
            put(tip[0] + dx - 1, tip[1] + dy - 1, "wood8", "leg")
    oval(HAT_DOME, HAT, "hat", keep=lambda x, y: y < BRIM_ROW)
    for x in range(BRIM[0], BRIM[1] + 1):
        put(x, BRIM_ROW, HAT[1] if x < BRIM[0] + 6 else HAT[0], "hat")
        put(x, BRIM_ROW + 1, HAT[0], "hat")
    for y in range(int(HAT_DOME[1] - HAT_DOME[3]) + 1, BRIM_ROW):
        put(int(HAT_DOME[0]), y, HAT[3] if y < HAT_DOME[1] - 3 else HAT[2], "hat")

    if not behind:
        hammer()

    # An outline all round, in the chitin's darkest.
    solid = [[color[y][x] != "" for x in range(W)] for y in range(H)]
    for y in range(H):
        for x in range(W):
            if solid[y][x]:
                continue
            if any(
                0 <= x + dx < W and 0 <= y + dy < H and solid[y + dy][x + dx]
                for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))
            ):
                color[y][x], part[y][x] = "chitin0", "outline"
    # The gaster's and the thorax's seam: where one meets the other.
    for y in range(H):
        for x in range(W - 1):
            a, b = part[y][x], part[y][x + 1]
            if {a, b} == {"gaster", "thorax"}:
                k = x if (a == "gaster") != left else x + 1
                color[y][k], part[y][k] = "chitin0", "outline"
    return color, part


def main() -> None:
    sheet = Image.new("RGBA", (W * len(FRAMES), H * 2), (0, 0, 0, 0))
    parts = Image.new("L", sheet.size, 0)
    for row, left in enumerate((False, True)):
        for i, frame in enumerate(FRAMES):
            color, part = draw(frame, left)
            for y in range(H):
                for x in range(W):
                    at = (i * W + x, row * H + y)
                    if color[y][x]:
                        hexa = PAL[color[y][x]].lstrip("#")
                        sheet.putpixel(at, tuple(int(hexa[k : k + 2], 16) for k in (0, 2, 4)) + (255,))
                    parts.putpixel(at, PARTS.index(part[y][x]) * 20)
    sheet.save(ROOT / "art/source/visitor_carpenter_ant.png")
    parts.save(ROOT / "art/source/visitor_carpenter_ant_parts.png")
    print("wrote art/source/visitor_carpenter_ant.png and its parts")


if __name__ == "__main__":
    main()
