"""Draws the bed, the jar's first bed, from data, on the palette.

    python art/source/draw_bed.py

A bug's first bed, seen in the jar's 3/4 view, its head at the back: a
walnut frame with an arched headboard (a heart inlaid in it, `HEART`)
between two posts with round knobs, a cream mattress, a puffy pillow, and a
pink patchwork quilt (`QUILT`) turned down under a band of sheet, its hem
hanging scalloped over the front rail, on four bun feet. Lit from the
upper left like everything else. Its frames, side by side, are the
manifest's (`assets/content/things/bed.json`): `rest` (made up), and
`build0` to `build2`, the carpenter ants building it (its makings in a
pile; its frame and headboard over bare slats; the mattress on, bare), and
`sheet`, made up with its covers off, which the game draws the quilt over
(cut from `rest`) as a bug is tucked in.

Writes `art/source/thing_bed.png` and, laid out the same, its parts
(`thing_bed_parts.png`: each pixel's part, `PARTS`, as a gray level, in
`draw_trampoline.py`'s parts: `top` faces up, `skirt` faces us, `leg` a
round post or rail, `pom` a ball), which `art/pipeline/build_things.py`
turns into its maps. Rerun both after changing it.
"""

from __future__ import annotations

import json
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
PAL = {c["name"]: c["hex"] for c in json.load(open(ROOT / "art/palette/palette.json"))["colors"]}
MANIFEST = json.load(open(ROOT / "assets/content/things/bed.json"))
W, H = MANIFEST["size"]

PARTS = ["none", "top", "rim", "skirt", "leg", "pom", "outline"]

# The mattress's top: its back edge on row BACK from BACK_X, its front edge
# on row FRONT from FRONT_X, each to the mirror column (W - 1 - x).
BACK, BACK_X = 24, 14
FRONT, FRONT_X = 40, 9

# The headboard: posts (columns, four wide) from POST_TOP down to the
# mattress, knobs on top; the panel between them arched from ARCH_TOP in
# its middle to ARCH_SIDE at the posts.
POSTS = (8, 60)
POST_TOP, KNOB = 6, 1
KNOB_ROWS = ("  ab  ", " abbc ", "abbccd", "abccdd", " bccd ", "  dd  ")
ARCH_TOP, ARCH_SIDE = 5, 12

# The heart inlaid in the headboard, a row of letters a row of it about its
# middle: a its shine, b its pink, c its shade.
HEART = [
    " ab   bb ",
    "abbb bbbc",
    "abbbbbbbc",
    " bbbbbbc ",
    "  bbbbc  ",
    "   bcc   ",
    "    c    ",
]
HEART_TOP = 9
HEART_COLORS = {"a": "blush1", "b": "rose8", "c": "coral1"}

# The pillow: a puffy rounded box on the mattress's back.
PILLOW = (18, 53, 19, 27)

# The turned-down sheet's band and the quilt's top edge, and how far its
# hem hangs over the front (its scallops one row lower every other patch).
FOLD = 31
HEM = FRONT + 5

# The quilt's patches, (columns, rows) a patch, and its two colors on top
# and hanging down in front (a step darker, facing us).
PATCH = (7, 3)
QUILT = {"top": ("rose8", "blush1"), "drape": ("coral1", "blush0")}

# The mattress's front face, the front rail under it, the feet.
FACE = (FRONT + 1, FRONT + 3)
RAIL = (FRONT + 4, FRONT + 7)
FEET = ((8, 11), (60, 63))
FOOT_ROW = H - 2


def side(y: float) -> int:
    """The mattress top's left edge on row [y] (its right is the mirror)."""
    k = (y - BACK) / (FRONT - BACK)
    return round(BACK_X + (FRONT_X - BACK_X) * k)


def arch(x: int) -> int:
    """The headboard's top row at column [x]."""
    middle = W / 2
    half = (POSTS[1] - POSTS[0]) / 2
    k = ((x + 0.5 - middle) / half) ** 2
    return round(ARCH_TOP + (ARCH_SIDE - ARCH_TOP) * k)


def draw(build: int | None = None, quilt: bool = True) -> tuple[list[list[str]], list[list[str]]]:
    """One frame: each pixel's palette name ("" clear) and its part. With
    [build], a stage of the carpenter ants building it: 0 its makings in a
    pile, 1 its frame and headboard over bare slats, 2 the bare mattress
    on. Without [quilt], made up but its covers off (`sheet`: the game
    draws the quilt over it from `rest`'s rows as a bug is tucked in)."""
    color = [["" for _ in range(W)] for _ in range(H)]
    part = [["none" for _ in range(W)] for _ in range(H)]

    def put(x: int, y: int, name: str, what: str) -> None:
        if 0 <= x < W and 0 <= y < H:
            color[y][x] = name
            part[y][x] = what

    if build == 0:
        pile(put)
        return outlined(color, part)

    # The headboard's panel: walnut planks, lit toward the left, a lighter
    # cap along its arch, the heart inlaid in its middle.
    left, right = POSTS[0] + 4, POSTS[1] - 1
    for x in range(left, right + 1):
        for y in range(arch(x), BACK + 1):
            light = (x - left) / (right - left)
            name = "wood12" if light < 0.3 else "wood10" if light < 0.75 else "wood9"
            if (x - left) % 9 == 8:
                name = "wood7"
            if y == arch(x):
                name = "wood14" if light < 0.6 else "wood12"
            put(x, y, name, "skirt")
    middle = W // 2
    for i, row in enumerate(HEART):
        for dx, ch in enumerate(row):
            if ch != " ":
                put(middle - len(row) // 2 + dx, HEART_TOP + i, HEART_COLORS[ch], "skirt")

    # The posts, round, and their knobs.
    for x0 in POSTS:
        for y in range(POST_TOP, BACK + 3):
            for dx, name in enumerate(("wood12", "wood10", "wood9", "wood5")):
                put(x0 + dx, y, name, "leg")
        for dy, row in enumerate(KNOB_ROWS):
            for dx, ch in enumerate(row):
                if ch != " ":
                    put(x0 - 1 + dx, KNOB + dy, {"a": "wood14", "b": "wood12", "c": "wood10", "d": "wood7"}[ch], "pom")

    # The side rails, from the posts down to the front feet, along the
    # mattress's sides.
    for y in range(BACK + 2, RAIL[1] + 1):
        x = side(min(y, FRONT)) - 1
        put(x, y, "wood10", "leg")
        put(x - 1, y, "wood12", "leg")
        put(W - 1 - x, y, "wood7", "leg")
        put(W - x, y, "wood5", "leg")

    # The front rail and the feet.
    for y in range(RAIL[0], RAIL[1] + 1):
        for x in range(FRONT_X - 2, W - FRONT_X + 2):
            name = "wood12" if y == RAIL[0] else "wood5" if y == RAIL[1] else "wood9"
            if y not in (RAIL[0], RAIL[1]) and x < FRONT_X + 6:
                name = "wood10"
            put(x, y, name, "skirt")
    for a, b in FEET:
        for y in range(RAIL[1] + 1, FOOT_ROW + 1):
            for x in range(a, b + 1):
                wide = y >= FOOT_ROW - 1
                if not wide and x in (a, b):
                    continue
                name = "wood12" if x <= a + 1 else "wood5" if x == b else "wood8"
                put(x, y, name, "leg")

    if build == 1:
        # Bare slats across where the mattress goes.
        for y in range(BACK + 2, FRONT + 1, 3):
            for x in range(side(y), W - side(y)):
                put(x, y, "wood10" if x < W // 2 else "wood9", "top")
                put(x, y + 1, "wood7", "top")
        return outlined(color, part)

    # The mattress: its top, a cream sheet lit toward the upper left, and
    # its front face a step darker.
    for y in range(BACK, FRONT + 1):
        for x in range(side(y), W - side(y)):
            u = (x - side(y)) / max(1, W - 2 * side(y))
            name = "cream2" if u + (y - BACK) / (FRONT - BACK) * 0.6 < 0.8 else "cream1"
            if build == 2 and (x - side(y)) % 5 == 4:
                name = "cream1"  # its ticking's stripes
            put(x, y, name, "top")
    for y in range(FACE[0], FACE[1] + 1):
        for x in range(FRONT_X, W - FRONT_X):
            put(x, y, "cream1" if y < FACE[1] else "cream0", "skirt")

    if build == 2:
        return outlined(color, part)

    # The pillow: puffy, lit on its top left, a seam round its middle.
    x0, x1, y0, y1 = PILLOW
    for y in range(y0, y1 + 1):
        for x in range(x0, x1 + 1):
            corner = (y in (y0, y1)) and (x in (x0, x0 + 1, x1 - 1, x1)) or (
                y in (y0 + 1, y1 - 1) and x in (x0, x1)
            )
            if corner:
                continue
            u, v = (x - x0) / (x1 - x0), (y - y0) / (y1 - y0)
            name = "cream3" if u * 0.7 + v < 0.8 else "cream2"
            if y == y0 + 1 and x0 + 3 <= x <= x0 + 10:
                name = "blush2"  # a shine
            edge = y == y1 or x in (x0, x1) or (y == y1 - 1 and x in (x0 + 1, x1 - 1))
            if edge:
                name = "cream0" if y == y1 or x == x1 else "cream1"
            put(x, y, name, "pom")
    # A dent in its middle, where a head will go.
    middle = (x0 + x1) // 2
    for dx in range(-6, 7):
        put(middle + dx, y0 + 4, "cream2", "pom")
    for dx in range(-4, 5):
        put(middle + dx, y0 + 5, "cream2", "pom")

    # The sheet's shade under the pillow.
    for x in range(x0 + 1, x1):
        if part[y1 + 1][x] == "top":
            put(x, y1 + 1, "cream1", "top")

    if not quilt:
        return outlined(color, part)

    # The turned-down sheet's band, then the quilt over the rest of the top.
    for y in range(FOLD - 1, FRONT + 1):
        for x in range(side(y), W - side(y)):
            if y == FOLD - 1:
                name = "cream1"  # the sheet, just under the band
            elif y == FOLD:
                name = "cream3" if x < W * 0.6 else "cream2"
            elif y == FOLD + 1:
                name = "cream1"
            else:
                name = patch(x, y, "top")
                if y == FOLD + 2:
                    name = {"rose8": "coral1", "blush1": "blush0"}[name]  # the band's shadow
                elif y == FRONT:
                    name = {"rose8": "rose9", "blush1": "blush2"}[name]  # its edge, catching the light
            put(x, y, name, "top")

    # It hangs down over the mattress's face and the rail's top, its hem
    # scalloped, each patch's middle a row lower.
    for x in range(FRONT_X - 1, W - FRONT_X + 1):
        k = (x - (FRONT_X - 1)) % PATCH[0]
        hem = HEM + (1 if 1 <= k <= PATCH[0] - 2 else 0)
        for y in range(FRONT + 1, hem + 1):
            name = patch(x, y, "drape")
            if y == hem:
                name = "coral0" if name == "coral1" else "rose7"
            put(x, y, name, "skirt")

    # Stitches: a cream dot where the quilt's patches meet.
    for y in range(FOLD + 2, HEM):
        for x in range(FRONT_X, W - FRONT_X):
            if part[y][x] in ("top", "skirt") and (x - FRONT_X) % PATCH[0] == 0 and (y - FOLD - 2) % PATCH[1] == 0:
                put(x, y, "cream3", part[y][x])

    return outlined(color, part)


def patch(x: int, y: int, where: str) -> str:
    """The quilt's color at (x, y): its patches checkered in its two
    colors, a step darker hanging down in front."""
    a, b = QUILT[where]
    i = (x - FRONT_X) // PATCH[0] + (y - FOLD - 2) // PATCH[1]
    return a if i % 2 == 0 else b


def planks(put, down: int = 0) -> None:
    """The frame's walnut planks, laid across each other."""
    for x0, x1, y in ((8, 58, 48), (16, 65, 44), (11, 44, 40)):
        for x in range(x0, x1):
            put(x, y + down, "wood12" if x < x0 + 5 else "wood10", "leg")
            put(x, y + 1 + down, "wood9", "leg")
            put(x, y + 2 + down, "wood5", "leg")


def folded(put, x0: int, x1: int, y0: int, y1: int) -> None:
    """The quilt folded up, its patches showing."""
    for y in range(y0, y1):
        for x in range(x0, x1):
            put(x, y, patch(x, y - y0 + FOLD + 2, "top" if y < y1 - 2 else "drape"), "skirt")


def plumped(put, x0: int, x1: int, y0: int, y1: int) -> None:
    """The pillow lying flat."""
    for y in range(y0, y1):
        for x in range(x0, x1):
            if y in (y0, y1 - 1) and x in (x0, x1 - 1):
                continue
            put(x, y, "cream3" if y < y0 + (y1 - y0) * 0.6 else "cream1", "pom")


def bedding(put, down: int = 0, linen: bool = True) -> None:
    """The mattress rolled up, a cream log with a spiral at its end, and,
    with [linen], the pillow and the folded quilt on top."""
    for y in range(30, 40):
        for x in range(19, 54):
            v = (y - 30) / 9
            put(x, y + down, "cream3" if v < 0.35 else "cream2" if v < 0.75 else "cream1", "pom")
    for (dx, dy), name in {
        (0, 2): "cream1", (1, 1): "cream1", (2, 1): "cream1", (3, 2): "cream0",
        (3, 3): "cream0", (2, 4): "cream2", (1, 3): "cream2", (0, 5): "cream1",
        (1, 6): "cream0", (2, 7): "cream1", (3, 6): "cream2",
    }.items():
        put(50 + dx, 30 + dy + down, name, "pom")
    if not linen:
        return
    folded(put, 33, 51, 23 + down, 30 + down)
    plumped(put, 20, 33, 24 + down, 30 + down)


def linens(put) -> None:
    """The folded quilt with the pillow on it, on the ground."""
    folded(put, 25, 47, FOOT_ROW - 7, FOOT_ROW + 1)
    plumped(put, 27, 45, FOOT_ROW - 14, FOOT_ROW - 7)


def pile(put) -> None:
    """The bed's makings in a pile: its planks, the bedding on them."""
    planks(put)
    bedding(put)


# What the carpenter ants fetch, cut and carry as they build it
# (`art/pipeline/build_story.py`): the planks with the bedding off them, the
# headboard on its way up and standing (the rest of its planks in front), and
# the bedding, the mattress, the pillow and quilt, the quilt and a rail by
# themselves.
PIECES = ("timber", "tilt", "head", "bedding", "mattress", "linens", "quilt", "rail")


def piece(name: str) -> tuple[list[list[str]], list[list[str]]]:
    """One of `PIECES`."""
    color = [["" for _ in range(W)] for _ in range(H)]
    part = [["none" for _ in range(W)] for _ in range(H)]

    def put(x: int, y: int, name: str, what: str) -> None:
        if 0 <= x < W and 0 <= y < H:
            color[y][x] = name
            part[y][x] = what

    if name in ("tilt", "head"):
        # The whole bed's headboard where it'll stay, its posts down to
        # the ground; tilted, it's foreshortened, its foot staying put.
        whole, parts = draw(1)
        foot = BACK + 14
        for y in range(BACK + 2, foot):
            for x in range(W):
                whole[y][x], parts[y][x] = "", "none"
            for x0 in POSTS:
                for dx, wood in enumerate(("wood12", "wood10", "wood9", "wood5")):
                    whole[y][x0 + dx], parts[y][x0 + dx] = wood, "leg"
        rows = foot if name == "head" else foot * 6 // 10
        for i in range(rows):
            y = i if name == "head" else i * foot // rows
            for x in range(W):
                if whole[y][x] and parts[y][x] not in ("outline", "top"):
                    put(x, foot - rows + i, whole[y][x], parts[y][x])
        planks(put)
    elif name == "timber":
        planks(put)
    elif name == "bedding":
        bedding(put, down=12)
    elif name == "mattress":
        bedding(put, down=12, linen=False)
    elif name == "linens":
        linens(put)
    elif name == "quilt":
        folded(put, 25, 47, FOOT_ROW - 7, FOOT_ROW + 1)
    elif name == "rail":
        for x in range(12, 60):
            put(x, FOOT_ROW - 2, "wood12" if x < 18 else "wood10", "leg")
            put(x, FOOT_ROW - 1, "wood9", "leg")
            put(x, FOOT_ROW, "wood5", "leg")
    return outlined(color, part)


def outlined(color: list[list[str]], part: list[list[str]]) -> tuple[list[list[str]], list[list[str]]]:
    """[color] and [part] with an outline all round, in the bark's darkest."""
    solid = [[color[y][x] != "" for x in range(W)] for y in range(H)]
    for y in range(H):
        for x in range(W):
            if solid[y][x]:
                continue
            if any(
                0 <= x + dx < W and 0 <= y + dy < H and solid[y + dy][x + dx]
                for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))
            ):
                color[y][x] = "bark2"
                part[y][x] = "outline"
    return color, part


def main() -> None:
    frames = MANIFEST["frames"]
    sheet = Image.new("RGBA", (W * len(frames), H), (0, 0, 0, 0))
    parts = Image.new("L", (W * len(frames), H), 0)
    for i, frame in enumerate(frames):
        build = int(frame[5:]) if frame.startswith("build") else None
        color, part = piece(frame) if frame in PIECES else draw(build, quilt=frame != "sheet")
        for y in range(H):
            for x in range(W):
                if color[y][x]:
                    hexa = PAL[color[y][x]].lstrip("#")
                    sheet.putpixel((i * W + x, y), tuple(int(hexa[k : k + 2], 16) for k in (0, 2, 4)) + (255,))
                parts.putpixel((i * W + x, y), PARTS.index(part[y][x]) * 40)
    sheet.save(ROOT / "art/source/thing_bed.png")
    parts.save(ROOT / "art/source/thing_bed_parts.png")
    print("wrote art/source/thing_bed.png and its parts")


if __name__ == "__main__":
    main()
