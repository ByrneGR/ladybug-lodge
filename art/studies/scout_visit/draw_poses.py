"""Scout's visit: her poses for bringing an egg to the jar. A study.

    .venv/bin/python art/studies/scout_visit/draw_poses.py

Scout only exists in the opening's art (`art/pipeline/build_scout.py` cuts
her from her painting, off the palette). Here she's snapped to the jar's
palette at the same size (one of her pixels is one fine pixel, so she's
150 across in a jar 352 wide and her head is about a ladybug's), and posed
for the six beats of her visit by redrawing small parts of her: her eyes
and mouth ([FACES]) and her near arm ([ARMS]). Nothing here is used by the
game.

Writes, beside this file: a PNG a pose (`flying`, `landed`, `smiling`,
`lifting`, `tipping`), `sheet.png` (all five, big, labeled) and `in_jar.png`
(her in the jar's own art beside the ladybug, for size).
"""

import json
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
INTRO = ROOT / "assets/images/intro"
PALETTE = json.load(open(ROOT / "art/palette/palette.json"))["colors"]
RGB = np.array(
    [[int(c["hex"][i : i + 2], 16) for i in (1, 3, 5)] for c in PALETTE], float
)
SIZE = (150, 122)
# Where the egg's foot sits in her basket (`IntroArt.eggSeat`).
SEAT = (57, 79)
EGG = (32, 34)


def snapped(img: Image.Image) -> Image.Image:
    """[img] in the jar's palette, its edge fully on or off."""
    a = np.asarray(img.convert("RGBA")).copy()
    rgb = a[..., :3].reshape(-1, 3).astype(float)
    near = ((rgb[:, None, :] - RGB[None]) ** 2).sum(-1).argmin(1)
    a[..., :3] = RGB[near].reshape(a.shape[:2] + (3,)).astype(np.uint8)
    a[..., 3] = np.where(a[..., 3] >= 128, 255, 0)
    return Image.fromarray(a)


BODY = snapped(Image.open(INTRO / "scout.png"))
BASKET = snapped(Image.open(INTRO / "scout_basket.png"))
WINGS = snapped(Image.open(INTRO / "scout_wings.png"))
EGG_ART = Image.open(ROOT / "assets/images/critters/ladybug_egg.png").convert(
    "RGBA"
).crop((0, 0, *EGG))

# Her own colors, read off her.
SKIN = BODY.getpixel((93, 32))
INK = BODY.getpixel((85, 32))
BLUSH = BODY.getpixel((85, 38))
TONGUE = BODY.getpixel((94, 39))
SHINE = BODY.getpixel((87, 30))


def nearest(rgb):
    """The palette color nearest [rgb], opaque."""
    i = ((RGB - np.array(rgb, float)) ** 2).sum(-1).argmin()
    return (*[int(v) for v in RGB[i]], 255)


SLEEVE = nearest((92, 128, 48))
SLEEVE_DARK = nearest((60, 88, 40))
GLOVE = nearest((140, 76, 50))
GLOVE_LIGHT = nearest((176, 104, 68))
JACKET_DARK = nearest((62, 84, 46))
LAP = nearest((104, 58, 40))
OUTLINE = nearest((44, 22, 26))

# Her eyes' boxes (left, top, right, bottom, inclusive), as painted.
EYES = [(83, 28, 89, 34), (98, 29, 103, 34)]


def dots(img, color, points):
    for x, y in points:
        img.putpixel((x, y), color)


def box(img, color, l, t, r, b):
    for y in range(t, b + 1):
        for x in range(l, r + 1):
            img.putpixel((x, y), color)


def happy_eye(img, eye):
    """[eye] shut in a smile: an arch."""
    l, t, r, b = eye
    box(img, SKIN, l, t, r, b)
    mid = (t + b) // 2
    arch = [(l, mid + 2), (l, mid + 1), (l + 1, mid)]
    arch += [(x, mid - 1) for x in range(l + 2, r - 1)]
    arch += [(r - 1, mid), (r, mid + 1), (r, mid + 2)]
    dots(img, INK, arch)
    dots(img, INK, [(x, mid) for x in range(l + 2, r - 1)])


def looking(img, eye, dx, dy):
    """[eye]'s shine moved, so she looks that way."""
    l, t, r, b = eye
    for y in range(t, b + 1):
        for x in range(l, r + 1):
            if img.getpixel((x, y)) == SHINE or sum(img.getpixel((x, y))[:3]) > 600:
                img.putpixel((x, y), INK)
    sx, sy = (l + r) // 2 + dx, (t + b) // 2 - 1 + dy
    box(img, SHINE, sx, sy, sx + 1, sy + 1)


def big_smile(img):
    """Her mouth wide open, glad."""
    box(img, SKIN, 90, 36, 98, 41)
    dots(img, INK, [(x, 36) for x in range(91, 98)])
    dots(img, INK, [(90, 37), (98, 37), (91, 38), (97, 38), (91, 39), (97, 39)])
    dots(img, INK, [(92, 40), (96, 40), (93, 41), (94, 41), (95, 41)])
    box(img, INK, 92, 37, 96, 38)
    box(img, TONGUE, 92, 39, 96, 39)
    box(img, TONGUE, 93, 40, 95, 40)
    # Her cheeks glow.
    box(img, BLUSH, 83, 37, 88, 39)
    box(img, BLUSH, 100, 36, 103, 38)


def soft_smile(img):
    """Her mouth shut in a small smile."""
    box(img, SKIN, 91, 37, 97, 41)
    dots(img, INK, [(91, 37), (92, 38), (93, 39), (94, 39), (95, 39), (96, 38), (97, 37)])


def disc(img, color, cx, cy, r):
    for y in range(int(cy - r - 1), int(cy + r + 2)):
        for x in range(int(cx - r - 1), int(cx + r + 2)):
            if (x - cx) ** 2 + (y - cy) ** 2 <= r * r:
                img.putpixel((x, y), color)


def patch(img, color, l, t, r, b):
    """What's drawn in the box, painted over flat."""
    for y in range(t, b + 1):
        for x in range(l, r + 1):
            if img.getpixel((x, y))[3]:
                img.putpixel((x, y), color)


def near_hand_off(img):
    """Her gloved hand let go of the reins: it and its cuff painted over
    with her lap. Her upper arm stays, to the elbow at [ELBOW]."""
    patch(img, LAP, 99, 54, 110, 61)
    dots(img, OUTLINE, [(x, 54) for x in range(99, 104)])


def far_hand_off(img):
    """Her other hand off the reins too, painted over with her jacket."""
    for y in range(53, 62):
        for x in range(83, 93):
            if sum(img.getpixel((x, y))[:3]) > 480:
                img.putpixel((x, y), JACKET_DARK)


ELBOW = (102, 52)


def arm(img, start, hand, over=None):
    """A sleeve from [start] to [hand], round and outlined, lit along its
    top, with her glove at the end. [over] is drawn between the sleeve and
    the glove (what the hand holds)."""
    (x0, y0), (x1, y1) = start, hand
    n = max(abs(x1 - x0), abs(y1 - y0))
    line = [(x0 + (x1 - x0) * i / n, y0 + (y1 - y0) * i / n) for i in range(n + 1)]
    for x, y in line:
        disc(img, OUTLINE, x, y, 3.3)
    for x, y in line:
        disc(img, SLEEVE_DARK, x, y, 2.3)
    for x, y in line:
        disc(img, SLEEVE, x - 0.5, y - 0.8, 1.6)
    if over is not None:
        over()
    glove(img, x1, y1)


def glove(img, x, y):
    disc(img, OUTLINE, x, y, 3.8)
    disc(img, GLOVE, x, y, 2.8)
    disc(img, GLOVE_LIGHT, x - 0.6, y - 1, 1.5)


def rig(wings: int, egg_in_basket: bool) -> Image.Image:
    """Her and the dragonfly with wing frame [wings] (0 spread to 3
    folded), the egg riding in her basket or not."""
    img = Image.new("RGBA", SIZE)
    img.alpha_composite(WINGS.crop((wings * 150, 0, wings * 150 + 150, 122)))
    img.alpha_composite(BODY)
    if egg_in_basket:
        img.alpha_composite(EGG_ART, (SEAT[0] - EGG[0] // 2, SEAT[1] - EGG[1]))
    img.alpha_composite(BASKET)
    return img


def flying():
    """Beats 1, 2 and 6: on the wing, the egg in her basket."""
    return rig(0, True)


def landed():
    """Beat 2: down on the sill, wings folded back, looking about."""
    img = rig(3, True)
    for eye in EYES:
        looking(img, eye, 1, 1)
    soft_smile(img)
    return img


def smiling():
    """Beat 3: she sees the bug she brought, grown. All in her face."""
    img = rig(3, True)
    for eye in EYES:
        happy_eye(img, eye)
    big_smile(img)
    return img


def lifting():
    """Beat 4: the egg out of the basket, held out in both hands to set
    down, her eyes on it."""
    img = rig(3, False)
    for eye in EYES:
        looking(img, eye, 2, 2)
    soft_smile(img)
    near_hand_off(img)
    far_hand_off(img)
    foot = (124, 72)
    # Her far hand shows on the egg's top; her near arm comes under it.
    arm(img, (101, 49), (112, 46))
    egg = lambda: img.alpha_composite(
        EGG_ART, (foot[0] - EGG[0] // 2, foot[1] - EGG[1])
    )
    arm(img, ELBOW, (114, 64), over=egg)
    glove(img, 116, 45)
    return img


def tipping():
    """Beat 5: she looks straight out at you, a hand to her hood, and
    winks."""
    img = rig(3, False)
    happy_eye(img, EYES[1])
    soft_smile(img)
    box(img, BLUSH, 83, 37, 88, 39)
    near_hand_off(img)
    arm(img, ELBOW, (108, 29))
    return img


POSES = [
    ("flying", "1 · Flying in", flying),
    ("landed", "2 · Landed on the sill", landed),
    ("smiling", "3 · She sees your bug", smiling),
    ("lifting", "4 · The hand-off", lifting),
    ("tipping", "5 · She looks at you", tipping),
]


def sheet(poses, zoom=4, across=3):
    pad, label = 12, 22
    cell = (SIZE[0] * zoom + pad, SIZE[1] * zoom + pad + label)
    rows = -(-len(poses) // across)
    out = Image.new(
        "RGBA", (across * cell[0] + pad, rows * cell[1] + pad), (112, 150, 62, 255)
    )
    d = ImageDraw.Draw(out)
    for i, (_, title, img) in enumerate(poses):
        x = pad + (i % across) * cell[0]
        y = pad + (i // across) * cell[1]
        big = img.resize((SIZE[0] * zoom, SIZE[1] * zoom), Image.NEAREST)
        out.alpha_composite(big, (x, y + label))
        d.text((x + 4, y), title, fill=(40, 28, 20, 255), font_size=18)
    return out


def in_jar(poses, zoom=3):
    """The top of the jar's own art (unlit): her landed on the sill, and
    down on the moss holding the egg out, the ladybug by her for size."""
    art = Image.open(ROOT / "assets/images/terrarium.png").convert("RGBA")
    art = art.crop((0, 0, 352, 330))
    by = {name: img for name, _, img in poses}
    bug_size = tuple(
        json.load(open(ROOT / "assets/content/critters/ladybug.json"))["stages"][
            -1
        ]["size"]
    )
    bug = Image.open(ROOT / "assets/images/critters/ladybug.png").convert("RGBA")
    bug = bug.crop((0, 0, *bug_size))
    # Her feet are the dragonfly's, 12 rows up from the bottom of her art.
    feet = 110
    art.alpha_composite(by["smiling"], (20, 158 - feet))
    art.alpha_composite(by["lifting"], (150, 262 - feet))
    art.alpha_composite(bug, (300 - bug_size[0] // 2, 268 - bug_size[1]))
    art.alpha_composite(bug, (70 - bug_size[0] // 2, 250 - bug_size[1]))
    return art.resize((art.width * zoom, art.height * zoom), Image.NEAREST)


def main():
    poses = [(name, title, draw()) for name, title, draw in POSES]
    for name, _, img in poses:
        img.save(HERE / f"{name}.png")
    sheet(poses).save(HERE / "sheet.png")
    in_jar(poses).save(HERE / "in_jar.png")


if __name__ == "__main__":
    main()
