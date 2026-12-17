"""Draws the adolescent ladybug's sheet, on the palette, at fine pixels.

    ../ladybug-lodge/.venv/bin/python art/source/draw_ladybug_adolescent.py [--big preview.png]

The adolescent is the grown ladybug (`draw_ladybug.py`) before its spots
come in: the same hood, antennae, face, feet and every pose, so it reads
as the same bug, with its shell changed ([shell]):

- no spots: each spot's pixels take the shell's shading on either side of
  it, so the shell's light runs on smoothly across it ([unspotted]);
- a shell a column narrower each side ([narrower]): still growing into it
  (the stage study, `art/studies/ladybug_stages/`);
- a glossy shine on each half ([GLOSS]), as v1's young ladybug had: new
  and smooth, where the grown one's spots break up its light.

Its wings are still too soft to fly on, so its sheet has no flight but
the liftoff and the beat it buzzes with (`CritterFlight.flutter`), and
two frames for landing badly ([STUMBLE], [STEADY]): pitched forward over
its front foot, eyes wide and wings askew, then catching itself, leaning
back with a sheepish wink. Frames in its manifest's `poses` order
([frames]). Writes `art/source/ladybug_adolescent.png` and its parts sheet
(`ladybug_adolescent_parts.png`). Rerun it, then
`art/pipeline/build_critters.py`, after changing it (or `draw_ladybug.py`).
"""

import importlib.util
import math
import sys
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[2]

spec = importlib.util.spec_from_file_location("draw_ladybug", ROOT / "art/source/draw_ladybug.py")
dl = importlib.util.module_from_spec(spec)
spec.loader.exec_module(dl)

GROWN = list(dl.BODY)
# The shell's rows, from where its shoulders show beside the chin; above
# [SPOTS_FROM] only its reds are repainted (the dark pixels there are the
# hood's shadow on it).
SHELL_FROM = 36
SPOTS_FROM = 42
# The light, as `draw_ladybug.py`'s shading and the stage study's: from the
# upper left, a little toward the viewer.
LIGHT = (-0.55, -0.65, 0.52)
# The shell's reds, darkest first, and where along the light (-1 to 1) the
# darkest starts and the shine begins.
RAMP = "rsSR"
DARKEST = -0.35
GLOSS_FROM = 0.9
# The shell's rows that narrow: from its shoulders down.
NARROW_FROM = 39
SPOT = "khH"


def unspotted(rows):
    """[rows] with the shell repainted as two smooth domes, one per half
    of it (either side of its seam), lit from the upper left like the
    rest of the bug: its spots go, and its light runs on unbroken. Each
    half's pixels are shaded by where they sit on an oval the size of the
    half ([RAMP], darkest first), with the shine ([GLOSS_FROM]) where the
    light's strongest. The outline, the seam and the hood's shadow on the
    shell's top ([SPOTS_FROM]) stay."""
    out = [list(r) for r in rows]
    halves = {-1: [], 1: []}
    for y in range(SHELL_FROM, len(rows)):
        seam = dl.seam_x(y)
        for x, ch in enumerate(rows[y]):
            if ch in ".K" or seam is None or x == seam:
                continue
            if y < SPOTS_FROM and ch not in dl.SHELL_COLORS:
                continue
            if abs(x - seam) <= 1 and ch in "k":
                continue
            halves[-1 if x < seam else 1].append((x, y))
    for side, px in halves.items():
        xs = [x for x, _ in px]
        ys = [y for _, y in px]
        x0, x1, y0, y1 = min(xs), max(xs) + 1, min(ys) - 3, max(ys) + 1
        cx, cy = (x0 + x1) / 2, (y0 + y1) / 2
        rx, ry = (x1 - x0) / 2 + 0.5, (y1 - y0) / 2 + 0.5
        for x, y in px:
            nx = (x + 0.5 - cx) / rx
            ny = (y + 0.5 - cy) / ry
            nz = math.sqrt(max(0.0, 1 - nx * nx - ny * ny))
            d = nx * LIGHT[0] + ny * LIGHT[1] + nz * LIGHT[2]
            if d >= GLOSS_FROM:
                out[y][x] = "L"
                continue
            i = int((d - DARKEST) / (GLOSS_FROM - DARKEST) * len(RAMP))
            out[y][x] = RAMP[max(0, min(len(RAMP) - 1, i))]
    return ["".join(r) for r in out]


def narrower(rows):
    """[rows] with the shell a column narrower each side, from its
    shoulders down: the column two in from each side's edge goes (the
    outline and its rim pixel stay), and the sides close in."""
    out = list(rows)
    for y in range(NARROW_FROM, len(rows)):
        row = rows[y]
        filled = [x for x, ch in enumerate(row) if ch != "."]
        if len(filled) < 8:
            continue
        a, b = filled[0] + 2, filled[-1] - 2
        row = row[:b] + row[b + 1:] + "."
        row = "." + row[:a] + row[a + 1:]
        out[y] = row
    return out


def shell(rows):
    return unspotted(narrower(rows))


dl.BODY = shell(GROWN)

# Landing badly: pitched forward over its front foot, its back foot off
# the ground, eyes wide, wings drooping askew; then caught, leaning back,
# feet planted wide, with a sheepish wink.
STUMBLE = dict(face_name="surprised", lean=(3, 1), settle=2, sway=(3, 3),
               wings=(22, -24, 2.0), open_=2,
               feet={"left": (-3, 2, 0), "right": (3, 0, 0)})
STEADY = dict(face_name="wink", lean=(-1, 0), settle=1, sway=(-3, -2),
              feet={"left": (-2, 0, 0), "right": (2, 0, 0)})


def frames():
    """Every frame, in the manifest's `poses` order: the grown one's, but
    for its flight (the liftoff and the plain beat only), then its
    hop-flutter's landing and the stumble."""
    grown = dl.frames()
    # rest .. walk7 (16), liftoff0..3 (4), pushOff, touchdown, fly0..5
    stand, liftoff, beat = grown[:16], grown[16:20], grown[22:28]
    faces = grown[46:-len(dl.AIR_KICK)]  # happy .. kickFollow (it can't fly)
    land = dl.frame(wings=dl.TOUCHDOWN, open_=dl.OPEN, settle=1, sway=(1, -1))
    return [*stand, *liftoff, *beat, land,
            dl.frame(**STUMBLE), dl.frame(**STEADY), *faces]


if __name__ == "__main__":
    fs = frames()
    im, parts = dl.render(fs)
    out = ROOT / "art/source/ladybug_adolescent.png"
    im.save(out)
    parts.save(out.with_name("ladybug_adolescent_parts.png"))
    print(out, im.size, len(fs))
    if "--big" in sys.argv:
        bg = Image.new("RGBA", im.size, (110, 135, 80, 255))
        bg.alpha_composite(im)
        bg.resize((im.width * 6, im.height * 6), Image.NEAREST).save(
            sys.argv[sys.argv.index("--big") + 1])
