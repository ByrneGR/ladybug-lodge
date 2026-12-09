"""Draws the mushroom's growth stages from data, on the palette.

    .venv/bin/python art/source/draw_mushroom.py [--big <dir>]

One rosy toadstool, grown from a nub in the soil to a big open cap the
ladybug can stand beside: four stages, every one on the same 26 x 32 canvas
(coarse pixels, twice the jar's: 52 x 64 of its pixels) with its foot at
(13, 32), so it stays put on its plot as it grows. Drawn at the jar's own
fine pixels, [D] to a coarse one (the outline, gills and spots are fine);
the shapes below are in coarse pixels.

- nub: a tiny cap just poking out of the soil;
- button: a round cap on a stub of stem;
- pin: a closed, egg-shaped cap up on its stem;
- grown: the cap opened wide (24 across) over a band of gills, a thick stem
  with a skirt, flaring at its foot.

Grown, it can be eaten: each bitten look (`bitten`: so many bites taken
from each side, the manifest's `bites`) is the grown mushroom with its
bites carved out of its cap ([carve]): a few overlapping circles a bite,
so the cut is scalloped like tooth marks, outlined in the cap's outline
with its cream flesh just inside, as a bitten mushroom shows white. The
stem, skirt and gills stay whole, and every bite is below the crown, so
the dome's round top does too. Written as `mushroom_grown_bitten_<left>_<right>.png`.

Only rose (cap, `rose2` the outline) and cream (spots, gills, stem,
flesh), as `art/pipeline/build_plants.py` reads them. The painted shading
is gentle: the light shader adds the rest. Writes
`art/source/mushroom_<stage>.png`, the bitten looks and the frames in
between stages (`<stage>_g<k>`: [between] eases each stage's shape
into the next, `growFrames` frames a stage, so it grows a little at a
time); `--big` also
writes them 12x an art pixel for a look. Rerun it, then
`art/pipeline/build_plants.py`, after changing the mushroom.
"""

from __future__ import annotations

import json
import math
import sys
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "art/pipeline"))
from content import bitten_looks, grow_frames  # noqa: E402

PAL = {c["name"]: c["hex"] for c in json.load(open(ROOT / "art/palette/palette.json"))["colors"]}
MANIFEST = json.loads((ROOT / "assets/content/plants/mushroom.json").read_text())
D = 2  # the jar's pixels to a coarse one, which the shapes are in
W, H = 26 * D, 32 * D
CX = W / 2  # the middle
LIGHT = (-0.6, -0.6, 0.53)  # from the upper left, like the jar's sun

OUTLINE = "rose2"
CAP = ["rose7", "rose8", "rose8", "rose9"]  # dark to light
SPOT = ["cream2", "cream3"]
STEM = ["cream0", "cream1", "cream2", "cream3"]
GILLS = ["cream0", "cream1"]
SHOULDER = 2.6  # how square a cap's shoulders are (2: an ellipse)
FLESH = ["cream2", "cream3"]  # a bite's cut face, just inside its outline: deeper, then at the edge
# The bites: each a list of circles (x, y, radius) on the left side
# (mirrored for the right), eaten in order (the manifest's `bites`, in the
# jar's pixels; here in coarse ones).
SITES = [[(x / D, y / D, r / D) for x, y, r in site] for site in MANIFEST.get("bites", {}).get("sites", [])]
UNBITTEN_ROWS = 15  # the cap's rows: below them (gills, skirt, stem) stays whole


def lit(nx: float, ny: float, ramp: list[str], bias: float = 0.0) -> str:
    """The ramp's color for a surface facing (nx, ny, up toward the viewer)."""
    nz = math.sqrt(max(0.0, 1 - nx * nx - ny * ny))
    d = nx * LIGHT[0] + ny * LIGHT[1] + nz * LIGHT[2] + bias
    i = int(round((d + 0.1) / 1.0 * (len(ramp) - 1)))
    return ramp[max(0, min(len(ramp) - 1, i))]


class Canvas:
    def __init__(self) -> None:
        self.px: dict[tuple[int, int], str] = {}

    def put(self, x: int, y: int, color: str) -> None:
        if 0 <= x < W and 0 <= y < H:
            self.px[(x, y)] = color

    def cap(self, top: float, base: float, half: float, rim: float, spots: list[tuple[float, float, float]], shoulder: float = SHOULDER) -> None:
        """A dome from row [top] down to [base], [half] wide either side of
        the middle, its front rim bowing [rim] rows lower in the middle (the
        jar is seen a little from above). [spots]: (x, y, radius), squashed
        as they near the rim. All in art pixels."""
        top, base, half, rim = top * D, base * D, half * D, rim * D
        spots = [(x * D, y * D, r * D) for x, y, r in spots]
        tall = base - top
        for y in range(H):
            for x in range(W):
                u = (x + 0.5 - CX) / half
                if abs(u) > 1:
                    continue
                bottom = base + rim * (1 - u * u)
                if y + 0.5 > base and abs(u) > 0.93:
                    continue  # the rim's ends tuck up into the dome
                v = (y + 0.5 - base) / tall  # -1 at the top, 0 at the base
                # Full shoulders (a superellipse), so its sides don't thin to
                # a one-pixel brim.
                if y + 0.5 < base - tall * max(0.0, 1 - abs(u) ** shoulder) ** (1 / shoulder) or y + 0.5 > bottom:
                    continue
                ny = min(0.0, v) * 0.75 + (0.35 if y + 0.5 > base else 0.0)
                color = lit(u * 0.8, ny, CAP)
                if y + 0.5 + D > bottom:  # the rim's underside, in shade
                    color = CAP[0]
                self.put(x, y, color)
        # No one-pixel-thin brim at its sides: a cap pixel with no cap above
        # or below it goes.
        for (x, y), name in list(self.px.items()):
            if name.startswith("rose") and not (
                self.px.get((x, y - 1), "").startswith("rose") or self.px.get((x, y + 1), "").startswith("rose")
            ):
                del self.px[(x, y)]
        for sx, sy, r in spots:
            squash = 1 - 0.45 * max(0.0, (sy - top) / tall)
            for y in range(H):
                for x in range(W):
                    dx, dy = (x + 0.5 - sx) / r, (y + 0.5 - sy) / (r * squash)
                    if dx * dx + dy * dy <= 1 and self.px.get((x, y), "").startswith("rose"):
                        self.put(x, y, SPOT[1] if dx + dy < -0.3 else SPOT[0])

    def gills(self, top: int, bottom: int, left: int, right: int) -> None:
        """Gills under a cap, art rows [top]..[bottom] and columns
        [left]..[right]: fine lines in two creams, a pixel each."""
        left, right = left * D, (right + 1) * D - 1
        for y in range(top * D, (bottom + 1) * D):
            for x in range(left, right + 1):
                self.put(x, y, GILLS[(x - left) % 2] if 0 < x - left < right - left else GILLS[0])

    def stem(self, top: float, bottom: float, widths: dict[float, float]) -> None:
        """An upright stem, art rows [top]..[bottom], centered; [widths]
        gives its width (art pixels) from that row down."""
        widths = {round(y * D): round(w * D) for y, w in widths.items()}
        width = widths[min(widths)]
        for y in range(round(top * D), round((bottom + 1) * D)):
            width = widths.get(y, width)
            left = int(CX - width / 2)
            for x in range(left, left + width):
                u = (x + 0.5 - CX) / (width / 2)
                self.put(x, y, lit(u * 0.9, 0.0, STEM, bias=-0.05))

    def outline(self) -> None:
        """A one-pixel line round everything drawn, inside its edge."""
        filled = set(self.px)
        edge = [
            (x, y)
            for (x, y) in filled
            if any((x + dx, y + dy) not in filled for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)))
            and y < H - 1  # the foot stands on the soil: no line along it
        ]
        for p in edge:
            self.px[p] = OUTLINE
        # The foot's corners still close the line.
        for (x, y), c in list(self.px.items()):
            if y == H - 1 and ((x - 1, y) not in filled or (x + 1, y) not in filled):
                self.px[(x, y)] = OUTLINE

    def image(self) -> Image.Image:
        im = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        for (x, y), name in self.px.items():
            h = PAL[name].lstrip("#")
            im.putpixel((x, y), tuple(int(h[i : i + 2], 16) for i in (0, 2, 4)) + (255,))
        return im


# Each stage's shape, in coarse pixels: its stem (top row, and its width
# from each row down: [Canvas.stem]), its cap ([Canvas.cap]), and, grown,
# its gills and skirt. [shape] draws one; [between] eases one into the next.
NUB = {
    "stem": (30, {30: 4}),
    "cap": dict(top=26, base=30, half=3.6, rim=0.6, shoulder=1.8, spots=[(11.6, 27.6, 0.9)]),
}
BUTTON = {
    "stem": (28, {28: 6, 30.5: 7, 31: 8}),
    "cap": dict(top=21, base=28, half=5.6, rim=0.8, shoulder=2.0, spots=[(10.6, 23.6, 1.3), (14.8, 24.2, 1.0), (12.4, 26.4, 0.8)]),
}
# Closed: taller than wide, its rim tucked against the stem.
PIN = {
    "stem": (22, {22: 6, 29.5: 7, 30.5: 8}),
    "cap": dict(top=10, base=22, half=6.6, rim=0.6, shoulder=SHOULDER, spots=[(9.6, 13.4, 1.6), (14.6, 12.6, 1.3), (12.4, 17.0, 1.3), (16.6, 17.6, 1.0), (8.4, 18.4, 0.9)]),
}
# Open: the cap wide over a band of gills, a skirt round the stem.
GROWN = {
    "stem": (18, {18: 8, 29: 8.5, 30: 9, 30.5: 10}),
    # The skirt: a frill round the stem, rows below the stem's top, half its
    # width (from the middle) and how far it's out (0 none, 1 full).
    "skirt": dict(rows=(3, 6), half=6, out=1.0),
    # The gills: the cap's underside, the rim bowing down over them; rows
    # below the cap's base, columns from the middle, and how far out.
    "gills": dict(rows=(1, 4), left=-8, right=7, out=1.0),
    "cap": dict(top=2, base=14, half=12.4, rim=1.2, shoulder=SHOULDER, spots=[(8.0, 6.2, 2.2), (15.4, 5.0, 1.8), (12.2, 10.4, 2.0), (19.8, 9.4, 1.7), (4.4, 11.6, 1.4), (21.6, 13.4, 1.1), (16.8, 13.6, 1.2)]),
}
SHAPES = [NUB, BUTTON, PIN, GROWN]


def width_at(stem: tuple[float, dict[float, float]], y: float) -> float:
    """A stem's width at coarse row [y]: the last of its widths at or above it."""
    _, widths = stem
    keys = sorted(widths)
    w = widths[keys[0]]
    for k in keys:
        if k <= y + 1e-9:
            w = widths[k]
    return w


def shape(s: dict) -> Canvas:
    """Draws a stage's shape ([SHAPES]), or one in between ([between])."""
    c = Canvas()
    top, widths = s["stem"]
    c.stem(top, 31, widths)
    if (skirt := s.get("skirt")) and skirt["out"] > 0:
        a, b = skirt["rows"]
        rows = range(round((top + a) * D), round((top + b) * D))
        half = skirt["half"] * D
        for i, y in enumerate(rows):
            for x in range(round(CX - half), round(CX + half)):
                u = (x + 0.5 - CX) / half
                c.put(x, y, STEM[0] if y >= rows[-1] - (D - 1) else lit(u * 0.9, -0.5 + 0.9 * i / max(1, len(rows) - D), STEM))
    cap = s["cap"]
    if (gills := s.get("gills")) and gills["out"] > 0:
        a, b = gills["rows"]
        base = round(cap["base"])
        c.gills(base + a, base + b - 1, round(13 + gills["left"]), round(13 + gills["right"]))
    c.cap(**cap)
    c.outline()
    return c


def ease(t: float) -> float:
    t = max(0.0, min(1.0, t))
    return t * t * (3 - 2 * t)


def lerp(a: float, b: float, t: float) -> float:
    return a + (b - a) * t


def spots_between(a: dict, b: dict, cap: dict, t: float) -> list[tuple[float, float, float]]:
    """The cap's spots part way from [a]'s cap to [b]'s, on the cap
    in between ([cap]): each of [b]'s spots comes from the nearest of [a]'s
    (each of [a]'s used once), gliding across the cap as it grows, and the
    rest swell up from nothing, as [a]'s with nowhere to go shrink away. A
    spot is placed by where it is on its cap (across it and down it), so it
    rides the cap as it swells."""

    def norm(capd, spot):
        x, y, r = spot
        return ((x - 13) / capd["half"], (y - capd["top"]) / (capd["base"] - capd["top"]), r / capd["half"])

    def place(u, v, r):
        return (13 + u * cap["half"], cap["top"] + v * (cap["base"] - cap["top"]), r * cap["half"])

    from_ = [norm(a, p) for p in a["spots"]]
    to = [norm(b, p) for p in b["spots"]]
    free = list(range(len(from_)))
    out = []
    for u, v, r in to:
        if free:
            j = min(free, key=lambda j: (from_[j][0] - u) ** 2 + (from_[j][1] - v) ** 2)
            free.remove(j)
            fu, fv, fr = from_[j]
            out.append(place(lerp(fu, u, t), lerp(fv, v, t), lerp(fr, r, t)))
        else:
            out.append(place(u, v, r * ease(t * 1.6 - 0.6)))
    for j in free:
        fu, fv, fr = from_[j]
        out.append(place(fu, fv, fr * (1 - ease(t * 1.6))))
    return [p for p in out if p[2] > 0.6]


def between(a: dict, b: dict, t: float) -> dict:
    """The shape [t] of the way (0 to 1) from stage shape [a] to [b]: the
    stem rises and thickens, the cap swells (its numbers eased between), its
    spots ride it ([spots_between]), and, opening, the gills show under its
    rim, then the skirt."""
    k = ease(t)
    (ta, wa), (tb, wb) = a["stem"], b["stem"]
    top = lerp(ta, tb, k)
    # Its width row by row, each read at the same share of the way down its
    # stem in both.
    rows = [r / D for r in range(round(top * D), 32 * D)]

    def share(y):
        return 0.0 if top >= 31 else (y - top) / (31 - top)

    widths = {y: round(lerp(width_at(a["stem"], ta + share(y) * (31 - ta)), width_at(b["stem"], tb + share(y) * (31 - tb)), k) * D) / D for y in rows}
    ca, cb = a["cap"], b["cap"]
    cap = {key: lerp(ca[key], cb[key], k) for key in ("top", "base", "half", "rim", "shoulder")}
    cap["spots"] = spots_between(ca, cb, cap, k)
    out = {"stem": (top, widths), "cap": cap}
    if "skirt" in b and "skirt" not in a:
        # It peels out from the stem: from the stem's own width to full.
        g = ease((k - 0.55) / 0.45)
        stem_half = width_at(b["stem"], tb + b["skirt"]["rows"][0]) / 2
        if g > 0.2:
            out["skirt"] = {**b["skirt"], "half": lerp(stem_half + 0.5, b["skirt"]["half"], g), "out": g}
    if "gills" in b and "gills" not in a:
        # They show under the rim as it lifts, widening out from the stem.
        g = ease((k - 0.3) / 0.6)
        lo, hi = b["gills"]["rows"]
        rows = round((hi - lo) * g)
        stem_half = width_at(out["stem"], top) / 2
        reach = min(1.0, cap["half"] / cb["half"])
        left = lerp(-stem_half - 1, b["gills"]["left"] * reach, g)
        right = lerp(stem_half, b["gills"]["right"] * reach, g)
        if rows > 0:
            out["gills"] = {**b["gills"], "rows": (lo, lo + rows), "left": left, "right": right, "out": g}
    return out


def nub() -> Canvas:
    return shape(NUB)


def button() -> Canvas:
    return shape(BUTTON)


def pin() -> Canvas:
    return shape(PIN)


def grown() -> Canvas:
    return shape(GROWN)


def near(p: tuple[int, int], cells) -> bool:
    return any((p[0] + ox, p[1] + oy) in cells for ox, oy in ((1, 0), (-1, 0), (0, 1), (0, -1)))


def carve(c: Canvas, circles: list[tuple[float, float, float]]) -> None:
    """Carves [circles] (coarse pixels) out of [c]'s cap, then outlines the
    cut and shows the flesh in the two rows of pixels just inside it. A pixel left
    with fewer than two neighbors goes too, so no sliver hangs off."""
    rows = UNBITTEN_ROWS * D
    cut = set()
    for x, y in list(c.px):
        if y >= rows:
            continue
        if any(((x + 0.5) / D - cx) ** 2 + ((y + 0.5) / D - cy) ** 2 <= r * r for cx, cy, r in circles):
            cut.add((x, y))
    if not cut:
        return
    for p in cut:
        del c.px[p]
    sides = ((1, 0), (-1, 0), (0, 1), (0, -1))
    while lone := [p for p in c.px if p[1] < rows and sum((p[0] + ox, p[1] + oy) in c.px for ox, oy in sides) < 2]:
        for p in lone:
            del c.px[p]
            cut.add(p)
    rim = {p for p in c.px if near(p, cut)}
    for p in rim:
        c.px[p] = OUTLINE
    flesh = [p for p in c.px if p not in rim and p[1] < rows and near(p, rim) and c.px[p] != OUTLINE]
    for p in flesh:
        c.px[p] = FLESH[1]
    # A second row of it where the cut is into the cap's rose, so it reads
    # as the cap's thickness rather than a line.
    for p in [p for p in c.px if p not in rim and p not in flesh and near(p, set(flesh)) and c.px[p].startswith("rose")]:
        c.px[p] = FLESH[0]


def bitten(left: int, right: int) -> Canvas:
    """The grown mushroom with its first [left] bites taken from its left
    side and [right] from its right ([SITES])."""
    c = grown()
    circles = [circle for site in SITES[:left] for circle in site]
    circles += [(W / D - x, y, r) for site in SITES[:right] for x, y, r in site]
    carve(c, circles)
    return c


STAGES = {"nub": nub, "button": button, "pin": pin, "grown": grown}
# Each stage but the last part way to the next, `growFrames` a stage
# (`<stage>_g<k>`, k of growFrames of the way), so it's seen growing.
FRAMES = grow_frames(MANIFEST)
STAGES |= {
    f"{name}_g{k}": (lambda i=i, k=k: shape(between(SHAPES[i], SHAPES[i + 1], k / FRAMES)))
    for i, name in enumerate(["nub", "button", "pin"])
    for k in range(1, FRAMES)
}
STAGES |= {f"grown_bitten_{l}_{r}": (lambda l=l, r=r: bitten(l, r)) for l, r in bitten_looks(MANIFEST)}


def main() -> None:
    big = Path(sys.argv[sys.argv.index("--big") + 1]) if "--big" in sys.argv else None
    for name, draw in STAGES.items():
        im = draw().image()
        im.save(ROOT / f"art/source/mushroom_{name}.png")
        if big:
            big.mkdir(parents=True, exist_ok=True)
            bg = Image.new("RGBA", im.size, (64, 90, 40, 255))
            bg.alpha_composite(im)
            bg.resize((W * 12 // D, H * 12 // D), Image.NEAREST).save(big / f"mushroom_{name}.png")


if __name__ == "__main__":
    main()
