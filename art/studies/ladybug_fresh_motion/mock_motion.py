"""Mock-ups of the fresh ladybug's motion: flying, hopping, new faces.

    .venv/bin/python art/studies/ladybug_fresh_motion/mock_motion.py <out_dir>

A study, not in the game. It reuses `art/source/draw_ladybug_fresh.py`'s
body, face and feet, on a wider canvas (76 x 68 fine pixels, 38 x 34 art
pixels: room for wings at its sides and for its feet to hang below it),
and draws what the fresh ladybug doesn't have yet:

- taking off: wings slide out from behind its shell, then the shell's
  halves swing apart from their hinge under its head ([open_shell]);
- the six-frame wing beat, with the feet hanging, kicking or reaching;
- the cheer's hop (crouch, stretch, land), and a turn's mid-frame;
- new faces: wink, surprised, sleeping, and eating (gulp, munch, yum).

Writes `sheet.png` (every frame in a row, unlit, on the palette),
`frames.json` (their names, in order) and `jar.png` (the jar's lower
panes and floor, the flight mock's backdrop).
"""

import json
import math
import sys
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / "art/source"))
import draw_ladybug_fresh as d  # noqa: E402

CW, CH = 76, 68
OX, OY = 20, 4  # the body's top-left on the wider canvas
GROUND = OY + d.H - 1

# More faces, in the fresh ladybug's style.
EYE_WINK = d.EYE_HAPPY
# Surprised: eyes a row taller (the lid lifts), a round open mouth.
EYE_WIDE = ["..KKK..",
            ".KkkkK.",
            "KkFFkkK",
            "KkFFkkK",
            "KkkkkkK",
            "KkkkkhK",
            "KhhhhhK",
            "KhooFhK",
            ".KoooK."]
MOUTH_O = ([".KKK.", "KmmmK", "KmMmK", ".KKK."], (16, 33))
MOUTH_GULP = ([".KKK.", "KmmmK", "KmMmK", "KmmmK", ".KKK."], (16, 32))
MOUTH_MUNCH = (["K.K.K", ".K.K."], (16, 34))
MOUTH_YUM = (["KKKKK", "KmmmK", ".KMMK", "..KK."], (16, 33))
MOUTH_SLEEP = ([".KK."], (17, 34))
d.FACES.update({
    "wink": dict(eyes=d.EYE, mouth=d.MOUTH_HAPPY, blush=d.BLUSH_HAPPY, right=EYE_WINK),
    "surprised": dict(eyes=EYE_WIDE, mouth=MOUTH_O, blush=d.BLUSH, look=-1),
    "sleeping": dict(eyes=d.EYE_SHUT, mouth=MOUTH_SLEEP, blush=d.BLUSH),
    "gulp": dict(eyes=d.EYE, mouth=MOUTH_GULP, blush=d.BLUSH, look=-1),
    "munch": dict(eyes=d.EYE_HAPPY, mouth=MOUTH_MUNCH, blush=d.BLUSH_HAPPY),
    "yum": dict(eyes=d.EYE_HAPPY, mouth=MOUTH_YUM, blush=d.BLUSH_HAPPY),
})


def face(cells, name):
    """`d.face`, plus a right eye of its own (a wink)."""
    out = d.face(cells, name)
    right = d.FACES[name].get("right")
    if right:
        ex, ey = d.EYES[1]
        for dy in range(d.EYE_BOX[1]):
            for dx in range(d.EYE_BOX[0]):
                out[(ex + dx, ey + dy)] = ("f", "round_dome", False)
        for dy, row in enumerate(right):
            for dx, ch in enumerate(row):
                if ch != ".":
                    out[(ex + dx, ey + dy)] = (ch, "round_dome", True)
    return out


def seam_x(y):
    """The shell's seam on body row [y]: the dark pixel nearest a line
    from (19, 41) to (15, 59)."""
    want = 19 - (y - 41) * 4 / 18
    best = None
    for x in range(13, 22):
        if d.BODY[y][x] in "Kk" and (best is None or abs(x - want) < abs(best - want)):
            best = x
    return best


HINGE = 40  # rows above this stay joined under the head


def open_shell(cells, spread):
    """The shell's halves swung apart about their hinge under the head:
    each half moves out by up to [spread] pixels at its bottom, less up
    toward the hinge; the dark body shows between them."""
    if not spread:
        return cells
    out = {}
    halves = {}
    for (x, y), v in cells.items():
        if y > HINGE and y < 61 and v[1] == "dome":
            s = seam_x(y)
            if x == s:
                continue
            halves[(x, y)] = -1 if x < s else 1
        else:
            out[(x, y)] = v
    # the body between the halves first
    for y in range(HINGE + 1, 61):
        s = seam_x(y)
        if s is None:
            continue
        k = math.ceil(spread * (y - HINGE) / (60 - HINGE))
        if not k or y >= 60:
            continue
        for x in range(s - k, s + k + 1):
            out[(x, y)] = ("H" if abs(x - s) < k - 1 else "h", "flat", True)
    for (x, y), side in halves.items():
        k = math.ceil(spread * (y - HINGE) / (60 - HINGE))
        out[(x + side * k, y)] = cells[(x, y)]
    # outline the halves' inner edges again
    for (x, y), side in halves.items():
        k = math.ceil(spread * (y - HINGE) / (60 - HINGE))
        nx = x + side * k
        inner = (nx - side, y)
        if inner in out and out[inner][1] == "flat" and out[(nx, y)][0] != "K":
            out[(nx, y)] = ("K", "outline", False)
    return out


# The wing's joints, behind the shell's shoulders (body coordinates).
JOINTS = [(6.5, 44.5, -1), (29.5, 44.5, 1)]


def wing(g, joint, side, length, angle, open_=0):
    """A wing from behind the shoulder, outward, [angle] degrees up from
    level: a pale membrane, paler on its leading edge, a vein, a soft plum
    outline. Drawn first, so the bug covers its root."""
    jx, jy = joint
    jx += OX + side * open_ * 0.5
    jy += OY
    a = math.radians(angle)
    dx, dy = side * math.cos(a), -math.sin(a)
    cx, cy = jx + dx * length / 2, jy + dy * length / 2
    ra, rb = length / 2 + 0.6, max(2.2, min(5.2, length * 0.3))
    inside = set()
    for y in range(CH):
        for x in range(CW):
            px, py = x + 0.5 - cx, y + 0.5 - cy
            u, v = px * dx + py * dy, -px * dy + py * dx
            # a teardrop: wider toward the tip
            w = rb * (0.65 + 0.35 * (u / ra + 1) / 2)
            if (u / ra) ** 2 + (v / w) ** 2 <= 1:
                inside.add((x, y))
    for x, y in inside:
        px, py = x + 0.5 - cx, y + 0.5 - cy
        u, v = px * dx + py * dy, -px * dy + py * dx
        lead = v * side < 0
        if any((x + ox, y + oy) not in inside for ox, oy in ((1, 0), (-1, 0), (0, 1), (0, -1))):
            ch = "h"
        elif abs(v - (0.8 if side > 0 else -0.8) * 0) < 0.55 and u > -ra * 0.6:
            ch = "C"  # the vein
        elif lead:
            ch = "F"
        elif u > ra * 0.55:
            ch = "p"  # a blush at the tip, catching the light
        else:
            ch = "f"
        g[y][x] = ch


def foot(g, left, bottom, extra=0):
    """A foot ([d.FOOT]) with its bottom on row [bottom], and [extra] rows
    of leg above it, so it hangs."""
    rows = [d.FOOT[0]] * extra + d.FOOT
    top = bottom - len(rows) + 1
    for fy, row in enumerate(rows):
        for fx, ch in enumerate(row):
            if ch != ".":
                put(g, OX + left + fx, top + fy, ch)


def put(g, x, y, ch):
    if 0 <= x < CW and 0 <= y < CH:
        g[y][x] = ch


def frame(*, face_name="rest", sway=(0, 0), step=None, settle=0, sag=0, stretch=0,
          wings=None, open_=0, feet=None):
    """One frame. [feet]: None stands (with [step]), else a dict per foot
    of (dx, bottom row up from the ground, extra leg rows)."""
    g = [[None] * CW for _ in range(CH)]
    if wings:
        for jx, jy, side in JOINTS:
            wing(g, (jx, jy + settle), side, *wings, open_=open_)
    for side, left in d.FEET.items():
        if feet is None:
            dx, up = (step or {}).get(side, (0, 0))
            foot(g, left + dx, GROUND - up)
        else:
            dx, up, extra = feet[side]
            foot(g, left + dx, GROUND - up, extra)
    cells = face(d.antennae(d.body(), sway), face_name)
    cells = open_shell(cells, open_)
    layers = [cells]
    if sag or stretch:
        shell = {p: v for p, v in cells.items() if v[1] in ("dome", "flat") and p[1] > 38 or p[1] > 38}
        head = {p: v for p, v in cells.items() if p not in shell}
        if sag:
            layers = [shell, {(x, y + sag): v for (x, y), v in shell.items()}, head]
        else:
            layers = [shell, {(x, y - stretch): v for (x, y), v in shell.items()},
                      {(x, y - stretch): v for (x, y), v in head.items()}]
    for layer in layers:
        for (x, y), v in layer.items():
            put(g, OX + x, OY + y + settle, v[0])
    return g


BEAT = [(20, 55), (20, 38), (20, 20), (20, 0), (18, -20), (15, 22)]
LIFTOFF = [(11, -25, 0), (14, -8, 1), (17, 12, 1), (20, 35, 2)]
OPEN = 2
UP = -2  # in flight the body rides two rows up, so the legs hang below it
HANG = {"left": (1, 0, 2), "right": (-1, 0, 2)}
KICK = {"left": (-2, 0, 2), "right": (3, 4, 0)}
REACH = {"left": (-2, 0, 3), "right": (2, 0, 3)}


def frames():
    f = []

    def add(name, g):
        f.append((name, g))

    add("rest", frame())
    add("breatheHalf", frame(sag=1))
    add("breathe", frame(settle=1))
    add("blinkHalf", frame(face_name="half"))
    add("blink", frame(face_name="shut"))
    add("twitchHalf", frame(sway=(0, 1)))
    add("twitch", frame(sway=(0, 3)))
    for i in range(8):
        add(f"walk{i}", frame(step=d.gait(i), sway=(d.WOBBLE[i], d.WOBBLE[i])))
    # the turn's middle: a blink with the antennae swung, so the flip reads
    add("turn", frame(face_name="half", sway=(2, -2)))
    # the cheer's hop: crouch, stretch up (in the air), land
    add("crouch", frame(face_name="happy", settle=2))
    add("stretch", frame(face_name="happy", stretch=1, sway=(-2, 2),
                         feet={"left": (1, 0, 3), "right": (-1, 0, 3)}))
    for i, (n, a, o) in enumerate(LIFTOFF):
        add(f"liftoff{i}", frame(wings=(n, a), open_=o, face_name="curious" if i == 3 else "rest",
                                 sway=(-1, 1) if i >= 2 else (0, 0)))
    for i, w in enumerate(BEAT):
        add(f"fly{i}", frame(wings=w, open_=OPEN, settle=UP, feet=HANG))
    for i, w in enumerate(BEAT):
        add(f"flyKick{i}", frame(wings=w, open_=OPEN, settle=UP, feet=KICK))
    for i, w in enumerate(BEAT):
        add(f"flyReach{i}", frame(wings=w, open_=OPEN, settle=UP - 1, feet=REACH))
    for i, w in enumerate(BEAT):
        add(f"flyHappy{i}", frame(wings=w, open_=OPEN, settle=UP, feet=HANG, face_name="happy"))
    add("happy", frame(face_name="happy"))
    add("curious", frame(face_name="curious", sway=(-2, 2)))
    add("sleepy", frame(face_name="sleepy"))
    add("sleeping", frame(face_name="sleeping", settle=1, sway=(1, -1)))
    add("sleepingBreathe", frame(face_name="sleeping", settle=2, sway=(1, -1)))
    add("wink", frame(face_name="wink", sway=(0, 2)))
    add("surprised", frame(face_name="surprised", sway=(-3, 3)))
    add("gulp", frame(face_name="gulp", sway=(-2, 2)))
    add("munch", frame(face_name="munch"))
    add("munchDown", frame(face_name="munch", settle=1))
    add("yum", frame(face_name="yum"))
    return f


def rgba(ch):
    h = d.PAL[d.KEY[ch]].lstrip("#")
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4)) + (255,)


if __name__ == "__main__":
    out = Path(sys.argv[1])
    out.mkdir(parents=True, exist_ok=True)
    fs = frames()
    sheet = Image.new("RGBA", (CW * len(fs), CH), (0, 0, 0, 0))
    for i, (_, g) in enumerate(fs):
        for y in range(CH):
            for x in range(CW):
                if g[y][x]:
                    sheet.putpixel((i * CW + x, y), rgba(g[y][x]))
    sheet.save(out / "sheet.png")
    (out / "frames.json").write_text(json.dumps({"cell": [CW, CH], "foot": [OX + 18, CH], "frames": [n for n, _ in fs]}))
    jar = Image.open(ROOT / "assets/images/terrarium.png").convert("RGBA").crop((0, 70, 176, 215))
    jar.save(out / "jar.png")
    if "--big" in sys.argv:
        bg = Image.new("RGBA", sheet.size, (110, 135, 80, 255))
        bg.alpha_composite(sheet)
        bg.resize((sheet.width * 4, sheet.height * 4), Image.NEAREST).save(out / "sheet_big.png")
    print(len(fs), "frames", sheet.size)
