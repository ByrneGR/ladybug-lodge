"""Draws the boombox, and the CDs it plays, from data, on the palette.

    python art/source/draw_boombox.py

The boombox: a chunky little teal lacquer boombox in the jar's 3/4 view
(its top a band of lighter teal over its front), a cream carrying handle
arching over it, two big speakers (cream rims, plum-dark cones with a
dust cap, a glint up and to the left, as lit from the upper left), a
little smoky CD door between them over three level lights (gold, red,
green), three coral buttons on its top and stubby feet. Its frames, side
by side, are the manifest's (`assets/content/things/boombox.json`): `rest`;
`beat`, on a beat of the music, its cones pushed out a pixel and its level
lights lit; then `build0` to `build2`, the carpenter ants building it (its
makings in a pile; its case, hollow; its speakers in, no handle yet).

Writes `art/source/thing_boombox.png` and, laid out the same, its parts
(`thing_boombox_parts.png`: each pixel's part, `PARTS`, as a gray level,
`build_things.py`'s), which `art/pipeline/build_things.py` turns into its
maps. Rerun both after changing it.

It also draws each CD's disc (`assets/content/cds/<id>.json`: its `label`,
two palette colors, light then dark) for the shop and the boombox's CD
picker: `assets/images/cds/<id>.png`, `CD` pixels square, a silvery disc
(the window sky's pale blues and creams, a rainbow sheen across it) round
a label in its colors with a hole in the middle. Not lit: they're only
ever drawn in the screens.
"""

from __future__ import annotations

import json
import math
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
PAL = {c["name"]: c["hex"] for c in json.load(open(ROOT / "art/palette/palette.json"))["colors"]}
MANIFEST = json.load(open(ROOT / "assets/content/things/boombox.json"))
W, H = MANIFEST["size"]

PARTS = ["none", "top", "rim", "skirt", "leg", "pom", "outline"]

# The case: its front from LEFT to RIGHT (inclusive), FRONT_TOP to
# FRONT_BOTTOM; its top a band TOP rows deep over it.
LEFT, RIGHT = 5, 50
FRONT_TOP, FRONT_BOTTOM = 15, 34
TOP = 4

# The speakers: their middles and radius (one more on the beat).
SPEAKERS = [(15.5, 24.5), (40.5, 24.5)]
RADIUS = 7.0

# The CD door and the level lights under it.
DOOR = (24, 18, 31, 22)
LIGHTS = [(24, "glow3", "glow0"), (27, "shell3", "shell1"), (30, "fern4", "fern2")]
LIGHTS_ROW = (26, 31)

# The handle: a round arch over the top from x HANDLE[0] to HANDLE[1],
# HANDLE_RISE rows over the top's back edge.
HANDLE = (13, 42)
HANDLE_RISE = 8

# Buttons on the top, and the feet.
BUTTONS = [19, 23, 33]
FEET = [(8, 11), (44, 47)]

# A CD's disc: its size in pixels, its label's radius, its hole's.
CD = 20
LABEL, HOLE = 5.2, 1.6
SHEEN = ["cream3", "blush2", "cream2", "lacquer4", "cream3"]


def draw(frame: str) -> tuple[list[list[str]], list[list[str]]]:
    color = [["" for _ in range(W)] for _ in range(H)]
    part = [["none" for _ in range(W)] for _ in range(H)]

    def put(x: int, y: int, name: str, what: str) -> None:
        if 0 <= x < W and 0 <= y < H:
            color[y][x] = name
            part[y][x] = what

    beat = frame == "beat"
    build = int(frame[5:]) if frame.startswith("build") else None

    if build == 0:
        # Its makings in a pile: two teal panels leaning on each other, a
        # speaker cone and the handle lying by them.
        for y in range(24, 35):
            for x in range(10, 30):
                if y - 24 > (x - 10) // 3:
                    put(x, y, "lacquer3" if y < 27 else "lacquer2", "skirt")
        for y in range(28, 36):
            for x in range(24, 44):
                put(x, y, "lacquer2" if y > 29 else "lacquer4", "top")
        cone(put, 37.5, 25.5, 5.5, beat=False)
        for x in range(8, 22):
            put(x, 36, "cream2", "leg")
        return outlined(color, part)

    # The feet.
    for x0, x1 in FEET:
        for x in range(x0, x1 + 1):
            put(x, FRONT_BOTTOM + 1, "chitin1", "leg")
            put(x, FRONT_BOTTOM + 2, "chitin1", "leg")
        put(x0, FRONT_BOTTOM + 1, "chitin2", "leg")

    # The top: a band of lighter teal, its front edge brightest.
    for y in range(FRONT_TOP - TOP, FRONT_TOP):
        inset = FRONT_TOP - y  # the back edge a pixel in at each side
        for x in range(LEFT + inset // 2, RIGHT - inset // 2 + 1):
            name = "lacquer4" if y == FRONT_TOP - 1 else "lacquer3"
            put(x, y, name, "top")

    # The front.
    for y in range(FRONT_TOP, FRONT_BOTTOM + 1):
        for x in range(LEFT, RIGHT + 1):
            name = "lacquer2"
            if y == FRONT_BOTTOM or x == RIGHT:
                name = "lacquer1"
            elif x == LEFT or y == FRONT_TOP:
                name = "lacquer3"
            put(x, y, name, "skirt")
    # A cream trim band along its bottom.
    for x in range(LEFT + 1, RIGHT):
        put(x, FRONT_BOTTOM - 2, "cream1", "skirt")

    if build == 1:
        # Hollow: its speaker holes dark, nothing in them.
        for cx, cy in SPEAKERS:
            for y in range(H):
                for x in range(W):
                    if math.hypot(x + 0.5 - cx, y + 0.5 - cy) <= RADIUS - 0.5:
                        put(x, y, "chitin0", "skirt")
        return outlined(color, part)

    for cx, cy in SPEAKERS:
        cone(put, cx, cy, RADIUS + (1.0 if beat else 0), beat=beat)

    # The CD door, smoky, with a glint; the level lights under it.
    x0, y0, x1, y1 = DOOR
    for y in range(y0, y1 + 1):
        for x in range(x0, x1 + 1):
            edge = x in (x0, x1) or y in (y0, y1)
            put(x, y, "chitin2" if edge else "ink0", "skirt")
    put(x0 + 1, y0 + 1, "cream2", "skirt")
    put(x0 + 2, y0 + 1, "cream1", "skirt")
    for x, lit, dim in LIGHTS:
        for y in range(LIGHTS_ROW[0], LIGHTS_ROW[1] + 1):
            # Lit on the beat; at rest only their lowest row glows.
            on = beat or y == LIGHTS_ROW[1]
            put(x, y, lit if on else dim, "skirt")
            put(x + 1, y, lit if on else dim, "skirt")

    if build == 2:
        return outlined(color, part)

    # The buttons on top.
    for bx in BUTTONS:
        for x in range(bx, bx + 3):
            put(x, FRONT_TOP - 2, "coral1", "pom")
            put(x, FRONT_TOP - 3, "blush1" if x == bx else "coral1", "pom")

    # The handle: two rows of cream along an arch, lit on its top.
    cx = (HANDLE[0] + HANDLE[1]) / 2
    rx = (HANDLE[1] - HANDLE[0]) / 2
    base = FRONT_TOP - TOP
    for x in range(HANDLE[0], HANDLE[1] + 1):
        u = (x + 0.5 - cx) / rx
        top = base - HANDLE_RISE * math.sqrt(max(0.0, 1 - u * u))
        for y in range(int(round(top)), int(round(top)) + 2):
            if y < base:
                put(x, y, "cream3" if y == int(round(top)) else "cream1", "leg")
    for x in (HANDLE[0], HANDLE[1]):
        for y in range(base - 3, base):
            put(x, y, "cream1", "leg")

    return outlined(color, part)


def cone(put, cx: float, cy: float, r: float, beat: bool) -> None:
    """A speaker at (cx, cy) of radius [r]: its cream rim, a dark cone
    lighter to the upper left, a dust cap, and a glint."""
    for y in range(H):
        for x in range(W):
            d = math.hypot(x + 0.5 - cx, y + 0.5 - cy)
            if d > r - 0.35:
                continue
            lit = (x + 0.5 - cx) + (y + 0.5 - cy) < 0
            if d > r - 1.3:
                name = "cream2" if lit else "cream0"
            elif d > r * 0.45:
                name = "chitin2" if lit else "chitin1"
            elif d > r * 0.2:
                name = "chitin3" if beat else "chitin2"
            else:
                name = "chitin3"
            put(x, y, name, "pom")
    put(int(cx - r * 0.5), int(cy - r * 0.5), "cream3", "pom")


def outlined(color, part):
    solid = [[color[y][x] != "" for x in range(W)] for y in range(H)]
    for y in range(H):
        for x in range(W):
            if solid[y][x]:
                continue
            if any(
                0 <= x + dx < W and 0 <= y + dy < H and solid[y + dy][x + dx]
                for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))
            ):
                color[y][x] = "lacquer0"
                part[y][x] = "outline"
    return color, part


def rgb(name: str) -> tuple[int, int, int, int]:
    h = PAL[name].lstrip("#")
    return tuple(int(h[k : k + 2], 16) for k in (0, 2, 4)) + (255,)


def disc(light: str, dark: str) -> Image.Image:
    """A CD: a silvery disc with a rainbow sheen across it, a label in
    [light] and [dark] and a hole in the middle, outlined in ink."""
    im = Image.new("RGBA", (CD, CD), (0, 0, 0, 0))
    c = CD / 2
    for y in range(CD):
        for x in range(CD):
            d = math.hypot(x + 0.5 - c, y + 0.5 - c)
            if d > c - 0.2:
                continue
            if d > c - 1.2:
                name = "ink0"
            elif d < HOLE:
                continue
            elif d < HOLE + 1:
                name = "cream1"
            elif d < LABEL:
                lit = (x + 0.5 - c) + (y + 0.5 - c) < -1
                name = light if lit else dark
            else:
                # The sheen: bands across it, corner to corner.
                k = ((x - y) / CD + 1) / 2
                name = SHEEN[min(len(SHEEN) - 1, int(k * len(SHEEN)))]
                if name not in PAL:
                    name = "cream2"
            im.putpixel((x, y), rgb(name))
    return im


def main() -> None:
    frames = MANIFEST["frames"]
    sheet = Image.new("RGBA", (W * len(frames), H), (0, 0, 0, 0))
    parts = Image.new("L", (W * len(frames), H), 0)
    for i, frame in enumerate(frames):
        color, part = draw(frame)
        for y in range(H):
            for x in range(W):
                if color[y][x]:
                    sheet.putpixel((i * W + x, y), rgb(color[y][x]))
                parts.putpixel((i * W + x, y), PARTS.index(part[y][x]) * 40)
    sheet.save(ROOT / "art/source/thing_boombox.png")
    parts.save(ROOT / "art/source/thing_boombox_parts.png")
    print("wrote art/source/thing_boombox.png and its parts")

    out = ROOT / "assets/images/cds"
    out.mkdir(parents=True, exist_ok=True)
    for path in sorted((ROOT / "assets/content/cds").glob("*.json")):
        cd = json.loads(path.read_text())
        light, dark = cd["label"]
        disc(light, dark).save(out / f"{cd['id']}.png", optimize=True)
        print(f"wrote assets/images/cds/{cd['id']}.png")


if __name__ == "__main__":
    main()
