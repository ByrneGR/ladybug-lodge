"""Draws the baby ladybug's sheet, on the palette, at fine pixels.

    ../ladybug-lodge/.venv/bin/python art/source/draw_ladybug_baby.py [--big preview.png]

The baby is a ladybug larva with the grown ladybug's own head: its hood,
antennae and face, traced in `draw_ladybug.py` (rows above [CHIN]), with
every face it makes (`FACES`). So it reads as the same bug, just little
and a baby: short antennae, a curl on top, rounder eyes set lower and a
pacifier ([stubby], [baby_face], [PACIFIER]):
a big head on a small, soft body. The body is a larva's ([SEGMENTS]):
round segments trailing off behind it to the left, smaller toward the
tail, in the chitin plum-browns (real ladybug larvae are near black) with
shell-orange spots on top, and three little legs under its front
segments ([LEGS]); the stage study (`art/studies/ladybug_stages/`) sized
it. Its canvas is [CW] x [CH], its foot at ([FOOT_X], [CH]).

Its frames, in its manifest's `poses` order: rest; breathing (its body
swells, [breathe]); blinking; an antenna's twitch; the eight-frame crawl
(a hump rolls along its body from tail to head, [HUMP], and its legs step,
[STEP]); then its faces (happy, crouched happy, curious, wink, surprised)
and eating (gulp, munch, munch bobbed down, yum). Writes
`art/source/ladybug_baby.png` and its parts sheet
(`ladybug_baby_parts.png`, `art/pipeline/parts.py`): the head as the grown
one's, the segments domes and small domes in turn (so each is its own),
the legs flat. Rerun it, then `art/pipeline/build_critters.py`, after
changing it.
"""

import importlib.util
import json
import math
import sys
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
PAL = {c["name"]: c["hex"] for c in json.load(open(ROOT / "art/palette/palette.json"))["colors"]}

spec = importlib.util.spec_from_file_location("draw_ladybug", ROOT / "art/source/draw_ladybug.py")
dl = importlib.util.module_from_spec(spec)
spec.loader.exec_module(dl)

CW, CH = 76, 52
# The grown head's rows that come with it: above its shell.
CHIN = 37
# Where the head's top-left (the grown body's (0, 0)) sits on the canvas.
HX, HY = 36, 1
# Where it meets the ground: under its middle legs.
FOOT_X = 46
GROUND = CH - 1

# Its body, front to tail: (middle x, middle y, half width, half height).
SEGMENTS = [(52.0, 42.0, 9.5, 7.0), (40.0, 43.0, 8.0, 6.2), (30.0, 44.0, 6.8, 5.4),
            (21.5, 44.8, 5.6, 4.6), (14.5, 45.5, 4.5, 3.8), (9.0, 46.2, 3.3, 2.9),
            (5.0, 46.8, 2.2, 2.0)]
BODY_RAMP = ["K", "k", "h", "H"]
# A spot on top of each segment but the tail: shell orange, lit on top.
SPOT_RAMP = ["S", "R", "L"]
# Its legs' columns (each a little dark nub two wide, under the front
# segments), front to back.
LEGS = [56, 48, 40]
LIGHT = (-0.55, -0.65, 0.52)

# The crawl: a hump rolling from its tail to its head. Segment i is raised
# HUMP[(frame + i) % 8] rows; its legs step, each (dx, rows up) on the
# frame, the middle one four frames after the others.
HUMP = [0, 0, 0, 1, 2, 2, 1, 0]
STEP = [(1, 0), (0, 0), (-1, 0), (-2, 0), (-2, 1), (-1, 2), (0, 2), (1, 1)]


def rgb(name):
    h = PAL[name].lstrip("#")
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4)) + (255,)


def shade(nx, ny, ramp):
    nz = math.sqrt(max(0.0, 1 - nx * nx - ny * ny))
    d = nx * LIGHT[0] + ny * LIGHT[1] + nz * LIGHT[2]
    i = int(round((d + 0.15) / 1.15 * (len(ramp) - 1)))
    return ramp[max(0, min(len(ramp) - 1, i))]


# What makes the head a baby's, not the grown one's: rounder eyes set
# [EYE_DROP] rows lower (more forehead), short antennae (their stalks'
# rows [STUBBY] dropped, the tips coming down to meet them), a curl of
# hair on top ([CURL], its top-left at [CURL_AT]) and a pacifier over its
# mouth ([PACIFIER]) but when it's grinning, surprised or eating.
EYE_DROP = 1
BABY_EYE = ["..KKK..",
            ".KkkkK.",
            "KFFkkkK",
            "KFFkkhK",
            "KkkkhhK",
            "KhhooFK",
            ".KoooK.",
            "..KKK.."]
STUBBY = (6, 7)
CURL = ["..KKK.",
        ".KoOoK",
        "KoKKoK",
        "KoK.K.",
        ".K....."]
CURL_AT = (15, 5)
# Kept simple so it reads at a glance: a wide, rounded mint shield over its
# mouth (mint, so it doesn't read as a beak on its warm face) with a round
# cream button in its middle.
dl.KEY.update({"t": "lacquer2", "T": "lacquer3", "w": "lacquer4"})
PACIFIER = ["..KKKKKKK..",
            ".KwwwwwTTK.",
            "KwFwKKKwTTK",
            "KwwKFFCKTTK",
            "KwTKFCcKTtK",
            ".KTTKKKTtK.",
            ".KKKKKKKKK."]
PACIFIER_AT = (13, 32)
PACIFIED = {"rest", "half", "shut", "curious", "happy", "hide"}


def baby_faces():
    """The grown faces with the baby's eyes: its open eye rounder."""
    faces = {}
    for name, f in dl.FACES.items():
        f = dict(f)
        if f["eyes"] is dl.EYE:
            f["eyes"] = BABY_EYE
        if f.get("right") is dl.EYE:
            f["right"] = BABY_EYE
        if name in PACIFIED:
            f["mouth"] = ([], (0, 0))
        faces[name] = f
    return faces


def baby_face(cells, name):
    """`dl.face` with the baby's faces and its eyes lower."""
    saved = dl.FACES, dl.EYES
    dl.FACES = baby_faces()
    dl.EYES = [(x, y + EYE_DROP) for x, y in saved[1]]
    try:
        return dl.face(cells, name)
    finally:
        dl.FACES, dl.EYES = saved


def stubby(cells):
    """[cells] with the antennae's stalks shortened: rows [STUBBY] dropped
    and the tips above them brought down."""
    out = {}
    n = len(STUBBY)
    for (x, y), v in cells.items():
        if y > 9 or 13 <= x <= 23:
            out[(x, y)] = v
        elif y in STUBBY:
            continue
        elif y < STUBBY[0]:
            side = 1 if x <= 12 else -1
            out[(x + side, y + n)] = v
        else:
            out[(x, y)] = v
    for dy, row in enumerate(CURL):
        for dx, ch in enumerate(row):
            if ch != ".":
                out[(CURL_AT[0] + dx, CURL_AT[1] + dy)] = (ch, "round_dome", False)
    return out


def head(face_name, sway):
    """The grown ladybug's head made a baby's, with [face_name] and its
    antennae swayed [sway], cut at its chin and outlined there: (x, y) on
    the canvas -> (ch, part, mark)."""
    cells = baby_face(stubby(dl.antennae(dl.body(), sway)), face_name)
    out = {}
    for (x, y), v in cells.items():
        if y > CHIN or v[0] in dl.SHELL_COLORS:
            continue
        # the shell's shoulder, beside its chin, isn't the head's
        if y >= 35 and x >= 29:
            continue
        out[(x, y)] = v
    # Its chin: the lowest pixel of each column is the outline.
    lowest = {}
    for (x, y) in out:
        if y > 20 and y > lowest.get(x, -1):
            lowest[x] = y
    for x, y in lowest.items():
        if out[(x, y)][1] != "outline":
            out[(x, y)] = ("K", "outline", False)
    if face_name in PACIFIED:
        for dy, row in enumerate(PACIFIER):
            for dx, ch in enumerate(row):
                if ch != ".":
                    out[(PACIFIER_AT[0] + dx, PACIFIER_AT[1] + dy)] = (ch, "small_dome", False)
    return {(x + HX, y + HY): v for (x, y), v in out.items()}


def limb(out, hip, tip):
    """A leg swung out of its nub, from [hip] to [tip] (canvas pixels):
    three pixels thick, lit along its top, outlined, with a round foot at
    the tip, so it reads plainly against the moss."""
    (hx, hy), (tx, ty) = hip, tip
    n = max(abs(tx - hx), abs(ty - hy), 1)
    leg = set()
    for k in range(n + 1):
        x = round(hx + (tx - hx) * k / n)
        y = round(hy + (ty - hy) * k / n)
        leg.update({(x, y - 1), (x, y), (x, y + 1)})
    # its foot: a round nub at the tip
    leg.update({(tx + ox, ty + oy) for ox in (-1, 0, 1, 2) for oy in (-1, 0, 1, 2)
                if abs(ox - 0.5) + abs(oy - 0.5) < 3})
    for (x, y) in leg:
        edge = any((x + ox, y + oy) not in leg for ox, oy in ((1, 0), (-1, 0), (0, 1), (0, -1)))
        top = (x, y - 1) not in leg or (x, y - 2) not in leg
        out[(x, y)] = ("K" if edge else "H" if top else "h", "flat", False)


def larva(swell=0.0, hump=None, step=None, kick=None, tail=None):
    """The body and legs: (x, y) -> (ch, part, mark). [swell] rows taller
    on top (breathing); [hump] each segment's rows raised; [step] each
    leg's (dx, rows up). [kick]: its front leg swung out to that tip (a
    ball kick, [KICK]) instead of standing; [tail]: each segment's (dx,
    rows up), the tail curled or whipped ([TAIL])."""
    out = {}
    hump = hump or [0] * len(SEGMENTS)
    for i, x0 in enumerate(LEGS):
        dx, up = (step or [(0, 0)] * len(LEGS))[i]
        if i == 0 and kick is not None:
            limb(out, (x0 + 1, GROUND - 3), kick)
            continue
        for lx in range(2):
            for ly in range(3):
                y = GROUND - ly - up
                out[(x0 + dx + lx, y)] = ("K" if ly == 0 or lx == 1 else "k", "flat", False)
    segs = []
    for i, (cx, cy, rx, ry) in enumerate(SEGMENTS):
        tx, ty = (tail or [(0, 0)] * len(SEGMENTS))[i]
        cx = cx + tx
        cy = cy - hump[i] - swell / 2 - ty
        ry = ry + swell / 2
        segs.append((cx, cy, rx, ry))
    # Back to front, so each segment overlaps the one behind it.
    taken = {}
    for i in reversed(range(len(segs))):
        cx, cy, rx, ry = segs[i]
        part = "dome" if i % 2 == 0 else "small_dome"
        for y in range(CH):
            for x in range(CW):
                dx, dy = (x + 0.5 - cx) / rx, (y + 0.5 - cy) / ry
                if dx * dx + dy * dy <= 1:
                    taken[(x, y)] = i
                    out[(x, y)] = (shade(dx * 0.8, dy * 0.8, BODY_RAMP), part, False)
        if i < len(segs) - 1:
            r = 1.6 if i < 4 else 1.1
            sx, sy = cx - rx * 0.1, cy - ry * 0.45
            for y in range(int(sy - 3), int(sy + 4)):
                for x in range(int(sx - 3), int(sx + 4)):
                    dx, dy = (x + 0.5 - sx) / r, (y + 0.5 - sy) / r
                    if dx * dx + dy * dy <= 1 and taken.get((x, y)) == i:
                        out[(x, y)] = (shade(dx * 0.7, dy * 0.7, SPOT_RAMP), part, False)
    # The outline: every body pixel touching the outside, or a segment in
    # front of it (the creases).
    body = {p for p, v in out.items() if v[1] != "flat"}
    for (x, y) in list(body):
        i = taken[(x, y)]
        for ox, oy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            n = (x + ox, y + oy)
            if n not in body or (taken.get(n, i) < i and ox == 1):
                out[(x, y)] = ("K", "outline", False)
                break
    return out


# Playing ball. A kick: its front leg's tip (canvas pixels) pulled back
# under it, swung out in front of its face (where the ball's met: the
# manifest's `ball` moves' `reach`), and up after it; the head rocks back,
# then forward into it ([KICK_LEAN]).
KICK = {"windup": (50, 47), "strike": (66, 47), "follow": (65, 41)}
KICK_LEAN = {"windup": -2, "strike": 2, "follow": 1}
# A tail smack, with its back to the ball: each segment's (dx, rows up),
# front to tail. Curled up over its back, then whipped down and back onto
# the moss (the tip's where it meets the ball), then lifting off it.
TAIL = {
    "windup": [(0, 0), (0, 1), (1, 3), (3, 7), (5, 12), (7, 17), (8, 21)],
    "strike": [(0, 0), (0, 0), (-1, 0), (-1, -1), (-2, -1), (-3, -1), (-3, -1)],
    "follow": [(0, 0), (0, 0), (0, 1), (-1, 2), (-1, 3), (-2, 5), (-2, 7)],
}
TAIL_LEAN = {"windup": 1, "strike": -1, "follow": 0}


def frame(face_name="rest", sway=(0, 0), swell=0.0, walk=None, settle=0,
          kick=None, tail=None):
    """One frame: the body, then the head over it ([settle] rows lower).
    [kick] or [tail]: a beat of a kick or a tail smack ([KICK], [TAIL])."""
    if kick is not None:
        cells = larva(swell, kick=KICK[kick])
        lean = KICK_LEAN[kick]
        for (x, y), v in head(face_name, sway).items():
            cells[(x + lean, y + settle)] = v
        return cells
    if tail is not None:
        cells = larva(swell, tail=TAIL[tail])
        lean = TAIL_LEAN[tail]
        for (x, y), v in head(face_name, sway).items():
            cells[(x + lean, y + settle)] = v
        return cells
    if walk is None:
        cells = larva(swell)
    else:
        hump = [HUMP[(walk + i) % 8] for i in range(len(SEGMENTS))]
        step = [STEP[walk], STEP[(walk + 4) % 8], STEP[walk]]
        cells = larva(swell, hump, step)
        settle += HUMP[walk % 8] // 2
    for (x, y), v in head(face_name, sway).items():
        cells[(x, y + settle)] = v
    return cells


def frames():
    """Every frame, in its manifest's `poses` order."""
    return [
        frame(),
        # breathe: its body swells, half then whole
        frame(swell=1),
        frame(swell=2),
        frame(face_name="half"),
        frame(face_name="shut"),
        # twitch: the right antenna's tip flicks out
        frame(sway=(0, 1)),
        frame(sway=(0, 3)),
        *[frame(walk=i, sway=(dl.WOBBLE[i], dl.WOBBLE[i])) for i in range(8)],
        frame(face_name="happy"),
        # crouch: happy, its head bobbed down onto its body
        frame(face_name="happy", settle=2),
        frame(face_name="curious", sway=(-2, 2)),
        frame(face_name="wink", sway=(0, 2)),
        frame(face_name="surprised", sway=(-3, 3)),
        frame(face_name="gulp", sway=(-2, 2)),
        frame(face_name="munch"),
        frame(face_name="munch", settle=1),
        frame(face_name="yum"),
        # a kick: wound up squinting, eyes shut tight on the strike, then
        # beaming; a tail smack: a cheeky squint, a wink as it lands, a grin
        frame(face_name="half", kick="windup", sway=(1, -1)),
        frame(face_name="munch", kick="strike", sway=(-2, 2)),
        frame(face_name="happy", kick="follow", sway=(-1, 1)),
        frame(face_name="half", tail="windup", sway=(1, 1)),
        frame(face_name="wink", tail="strike", sway=(-2, 2), settle=1),
        frame(face_name="happy", tail="follow"),
        # hide and seek: hiding, its head bobbed low; peeking, its tail
        # curled up over its back (the part that pokes out); a giggle
        frame(face_name="hide", settle=2, sway=(3, -3)),
        frame(face_name="peek", tail="windup", settle=1, sway=(-1, 3)),
        frame(face_name="giggle", settle=2, sway=(2, -2)),
        frame(face_name="giggle", settle=1, sway=(-1, 1)),
        lying(),
    ]


# Lying in bed on its back (`CritterPose.lying`), its head on the pillow:
# its segments run down the mattress toward the foot of the bed, seen from
# above it, each nearer one smaller and drawn over the one before, with
# their spots ([LYING_SEGMENTS]: middle x, middle y, half width, half
# height). Only its rows from [LYING_TOP] (its manifest's `chin`, where the
# game stops drawing its head: above its tail's first segment, which pokes
# up beside its chin standing) for `draw_ladybug.py`'s [LYING_ROWS]; the
# bottom of its head (its chin and pacifier) is drawn over them.
LYING_TOP = 37
LYING_SEGMENTS = [(54.0, 39.0, 10.5, 5.6), (54.0, 43.4, 8.6, 3.6),
                  (54.0, 46.4, 6.6, 2.5), (54.0, 48.2, 4.4, 1.4)]


def lying():
    out, taken = {}, {}
    bottom = LYING_TOP + dl.LYING_ROWS
    for i, (cx, cy, rx, ry) in enumerate(LYING_SEGMENTS):
        part = "dome" if i % 2 == 0 else "small_dome"
        for y in range(LYING_TOP, min(bottom, CH)):
            for x in range(CW):
                dx, dy = (x + 0.5 - cx) / rx, (y + 0.5 - cy) / ry
                if dx * dx + dy * dy <= 1:
                    taken[(x, y)] = i
                    out[(x, y)] = (shade(dx * 0.8, dy * 0.8, BODY_RAMP), part, False)
        if i < len(LYING_SEGMENTS) - 1:
            for side in (-1, 1):
                sx, sy = cx + side * rx * 0.45, cy - ry * 0.15
                r = 1.7 - i * 0.3
                for y in range(int(sy - 3), int(sy + 4)):
                    for x in range(int(sx - 3), int(sx + 4)):
                        dx, dy = (x + 0.5 - sx) / r, (y + 0.5 - sy) / (r * 0.8)
                        if dx * dx + dy * dy <= 1 and taken.get((x, y)) == i:
                            out[(x, y)] = (shade(dx * 0.7, dy * 0.7, SPOT_RAMP), part, False)
    # the outline: every body pixel touching the outside, or a nearer
    # segment drawn over it (the creases); its top row runs on under its
    # chin, so it's left open
    for (x, y) in list(out):
        i = taken[(x, y)]
        for ox, oy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            n = (x + ox, y + oy)
            if n[1] < LYING_TOP:
                continue
            if n not in out or taken[n] > i:
                out[(x, y)] = ("K", "outline", False)
                break
    for (x, y), v in head("rest", (0, 0)).items():
        if y >= LYING_TOP:
            out[(x, y)] = v
    return out

def main():
    out = frames()
    sheet = Image.new("RGBA", (CW * len(out), CH), (0, 0, 0, 0))
    parts = Image.new("RGBA", sheet.size, (0, 0, 0, 0))
    for i, cells in enumerate(out):
        for (x, y), (ch, part, mark) in cells.items():
            if not (0 <= x < CW and 0 <= y < CH):
                continue
            sheet.putpixel((i * CW + x, y), rgb(dl.KEY[ch]))
            key = dl.KEYS[part]
            if mark:
                key = tuple((v + 1) // 2 for v in key)
            parts.putpixel((i * CW + x, y), key + (255,))
    sheet.save(ROOT / "art/source/ladybug_baby.png")
    parts.save(ROOT / "art/source/ladybug_baby_parts.png")
    if "--big" in sys.argv:
        path = Path(sys.argv[sys.argv.index("--big") + 1])
        bg = Image.new("RGBA", sheet.size, rgb("cream3"))
        bg.alpha_composite(sheet)
        bg.resize((sheet.width * 6, sheet.height * 6), Image.NEAREST).save(path)


if __name__ == "__main__":
    main()
