"""Draws the room's cat up and about, on the palette, at fine pixels.

    .venv/bin/python art/source/draw_cat_moves.py [--big preview.png]

The calico of `draw_cat.py` on its feet, facing right: its head is that
one's own ([HEAD], held level, [LEVEL]), its body, legs and banded tail are
drawn here as soft tubes ([Pose]) in its patches, each part outlined and
shaded as the sleeping cat is. Writes `assets/images/room_cat_moves.png`:
[FRAMES] in a row, each [CW] x [CH], feet [BELOW] rows above the bottom one
(room for its tail to hang over the frame's edge as it curls up). The game
reads it as `CatMove` (`lib/scene/layers/room_cat.dart`): keep its order and
layout in step. The planted feet slide back [STEP] pixels a walk frame, so
it doesn't skate if it goes on as much. The frames between two poses are
drawn from poses part way from one to the other ([between]): [LOWER] from
standing down to a crouch, [CURL] from the crouch to curled up ([CURLED]),
whose head and outline are the sleeping cat's, so it changes to that one
without a jump. Rerun it (and `draw_cat.py`) after changing the cat.
"""

import math
import sys
from dataclasses import dataclass, replace

from PIL import Image

import draw_cat as cat

BELOW = 23  # rows under its feet, for its tail hanging down
CW, CH = 80, 50 + BELOW
FEET = CH - 1 - BELOW  # the row its feet stand on
X0 = 7  # clear columns left of the poses' own, for the tail
STEP = 1
WALK = 16
STANCE = 10  # walk frames of each foot's 16 it spends on the ground
LOWER = 3  # frames between standing and the crouch
CURL = 5  # frames between the crouch and curled up

# How much the head's right side is lifted, rows a column, to hold level the
# head the sleeping cat rests tilted.
LEVEL = 0.2
HEAD_MID = 41
HEAD_AT = (23, 0)  # the head's left column and top row in the sleeping cat


@dataclass
class Pose:
    """Points are (x, up), up from the feet's row, [X0] left of the
    cell's."""
    rump: tuple = (18, 16)
    chest: tuple = (38, 16)
    rump_r: float = 9.5
    chest_r: float = 9
    head: tuple = (34, 14)  # its left column and its bottom row
    # each foot, off its hip or shoulder: near back, near front, far back, far front
    feet: tuple = ((0, 0), (0, 0), (0, 0), (0, 0))
    tail: tuple = ((11, 19), (4, 22), (1, 30), (4, 38), (9, 41))
    tail_r: tuple = (3.6, 3.4)  # how thick its tail is, root and tip
    eyes: str = "open"
    level: float = LEVEL  # how level its head is held: 0 as it sleeps
    paw: tuple = None  # where its near front paw is, held up to wash


def tube(points, r0, r1, n=60):
    """A smooth curve through [points] (Catmull-Rom) as circles, its
    radius going from r0 to r1: (x, up, r, how far along)."""
    pts = [points[0], *points, points[-1]]
    out = []
    spans = len(points) - 1
    for i in range(n + 1):
        t = i / n * spans
        k = min(int(t), spans - 1)
        u = t - k
        p0, p1, p2, p3 = pts[k:k + 4]
        xy = [0.5 * (2 * b + (c - a) * u + (2 * a - 5 * b + 4 * c - d) * u * u
                     + (3 * b - a - 3 * c + d) * u ** 3)
              for a, b, c, d in zip(p0, p1, p2, p3)]
        out.append((xy[0], xy[1], r0 + (r1 - r0) * i / n, i / n))
    return out


def fill(circles, family):
    """The cells under [circles]; [family] says each one's from (x, up,
    how far along)."""
    cells = {}
    for y in range(CH):
        up = FEET - y
        for x in range(-X0, CW - X0):
            best = None
            for cx, cu, r, t in circles:
                d = math.hypot(x - cx, up - cu) - r
                if d <= 0 and (best is None or d < best[0]):
                    best = (d, t)
            if best:
                cells[(x, y)] = family(x, up, best[1])
    return cells


def head_cells(pose):
    # the sleeping cat's head, leveled; its cheeks closed under the paws
    src = {p: c for p, c in cat.grid().items() if cat.inside(cat.HEAD, *p) and p[1] < 27}
    lift = lambda x: round((x - HEAD_MID) * pose.level)
    x0, bottom = round(pose.head[0]), pose.head[1]
    dx, dy = x0 - HEAD_AT[0], (FEET - round(bottom)) - 25
    move = lambda x, y: (x + dx, y - lift(x) + dy)
    cells = {move(*p): c for p, c in src.items()}
    # each eye, and the nose with the mouth, lifts as one so it keeps its shape
    rigid = lambda x, y, mid: (x + dx, y - lift(mid) + dy)
    eye = lambda x, y: rigid(x, y, 34 if x < 40 else 46)
    eyes = {"open": cat.EYES_OPEN, "half": cat.EYES_HALF, "shut": cat.EYES_SHUT}[pose.eyes]
    face = [(eye(*p), cat.DARK) for p in eyes]
    if pose.eyes == "open":
        face += [(eye(*p), "cream3") for p in cat.SHINE]
    face += [(rigid(*p, 40), "blush0") for p in cat.NOSE]
    face += [(rigid(*p, 40), cat.LINE) for p in cat.MOUTH]
    face += [(move(*p), "blush2") for p in cat.BLUSH]
    lines = [[move(*p) for p in cat.HEAD_LINES[0]]]
    return cells, lines, face


def frame(pose):
    img = {}

    def lay(cells, lines=(), face=(), keep=(), dim=False):
        painted = cat.paint(cells, lines, face, keep_edges=keep)
        for p, tone in painted.items():
            if dim:
                tone = {"cream3": "cream1", "cream2": "cream1"}.get(tone, tone)
            img[p] = tone

    rx, ru = pose.rump
    cx, cu = pose.chest
    hips = [(rx - 1, ru - 4), (cx + 1, cu - 4), (rx + 5, ru - 4), (cx + 6, cu - 4)]

    def leg(i, dim):
        hx, hu = hips[i]
        fx, fu = pose.feet[i]
        foot = (hx + fx, 3 + fu)
        back = i % 2 == 0
        # back legs bend back at the hock, front ones hardly at all
        knee = ((hx + foot[0]) / 2 + (-1.5 if back else 0.5), (hu + foot[1]) / 2)
        circles = tube([(hx, hu), knee, foot], 4.2 if back else 3.6, 3)
        circles += [(foot[0] + 1.2, foot[1] - 0.4, 3.2, 1)]
        fam = lambda x, up, t: ("b" if t < 0.45 else "w") if back else "w"
        cells = fill(circles, fam)
        # joins the body with no line across it
        top = FEET - (hu - 3)
        lay(cells, keep=[lambda x, y: y <= top] if not dim else (), dim=dim)

    leg(2, True)
    leg(3, True)
    stripes = lambda x, up, t: "b" if t > 0.8 else "w" if t > 0.62 or 0.28 < t <= 0.45 else "o"
    lay(fill(tube(pose.tail, *pose.tail_r), stripes))

    def patches(x, up, t):
        # an orange saddle over its back, brown over its rump
        mx = rx + (cx - rx) * 0.45
        mu = ru + (cu - ru) * 0.45 + 9
        if ((x - rx + 5) / 7.5) ** 2 + ((up - ru + 1) / 9.5) ** 2 < 1:
            return "b"
        return "o" if ((x - mx) / 10) ** 2 + ((up - mu) / 6.5) ** 2 < 1 else "w"

    mid = ((rx + cx) / 2, (ru + cu) / 2 + 0.8)
    lay(fill(tube([pose.rump, mid, pose.chest], pose.rump_r, pose.chest_r), patches))
    leg(0, False)
    if not pose.paw:
        leg(1, False)
    cells, lines, face = head_cells(pose)
    lay(cells, lines, face)
    if pose.paw:
        # held up to its mouth, in front of its face
        lay(fill(tube([(cx + 3, cu - 3), (cx + 9, cu - 4), pose.paw], 3.4, 3.4), lambda x, up, t: "w"))
    return img


def walking(i):
    """Frame [i] of its walk: each foot is planted for [STANCE] frames,
    sliding back [STEP] a frame, then lifts and swings forward; one foot
    after another (near back, near front, far back, far front)."""
    feet = []
    for lead in (0, 12, 8, 4):
        k = (i + lead) % WALK
        front = STEP * (STANCE - 1) / 2
        if k < STANCE:
            feet.append((front - STEP * k, 0))
        else:
            u = (k - STANCE + 1) / (WALK - STANCE + 1)
            feet.append((-front + 2 * front * u, 3 * math.sin(math.pi * u)))
    bob = 1 if i % 8 in (2, 3, 4, 5) else 0
    sway = math.sin(2 * math.pi * i / WALK)
    s = Pose()
    return replace(
        s, feet=tuple(feet),
        rump=(s.rump[0], s.rump[1] + bob), chest=(s.chest[0], s.chest[1] + bob),
        head=(s.head[0], s.head[1] + (1 if i % 8 in (4, 5, 6, 7) else 0)),
        tail=tuple((x + sway * 1.6 * (j / 4) ** 1.3, u + bob) for j, (x, u) in enumerate(s.tail)))


STAND = Pose()
SWISH = Pose(tail=((11, 19), (4, 22), (2, 30), (1, 38), (-1, 43)))
SIT = Pose(rump=(20, 10), chest=(33, 19), rump_r=10, chest_r=9, head=(27, 19),
           feet=((4, 0), (0, 0), (4, 0), (0, 0)),
           tail=((12, 5), (5, 4), (0, 6), (-2, 11), (1, 15)))
CROUCH = Pose(rump=(17, 11), chest=(37, 10), head=(34, 7),
              feet=((3, 0), (3, 0), (3, 0), (3, 0)),
              tail=((10, 11), (4, 8), (1, 8), (-1, 11), (1, 15)))
LEAP = Pose(rump=(19, 17), chest=(38, 23), rump_r=9, chest_r=8.5, head=(37, 21),
            feet=((-9, 2), (10, 13), (-6, 0), (9, 16)),
            tail=((11, 19), (6, 22), (3, 26), (2, 31), (4, 35)))
FALL = Pose(rump=(18, 23), chest=(37, 17), rump_r=9, chest_r=8.5, head=(37, 13),
            feet=((-5, 11), (6, 1), (-2, 9), (6, 3)),
            tail=((11, 27), (7, 33), (5, 38), (7, 42), (11, 44)))
BOW = Pose(rump=(16, 18), chest=(37, 9), rump_r=9, chest_r=8, head=(37, 4),
           feet=((-1, 0), (9, 0), (-1, 0), (9, 0)), eyes="shut",
           tail=((10, 23), (6, 29), (5, 35), (8, 40), (13, 41)))

# Curled up as the sleeping cat is (its head lifted, as it lies down and
# before it gets up): its head just where that one's is, its body a mound
# behind it, its paws under its chin and its tail hanging over the edge.
CURLED = Pose(rump=(19, 11), chest=(30, 15), rump_r=11, chest_r=13.5, head=(31, 4), level=0,
              feet=((4, 0), (10, 0), (2, 0), (13, 0)),
              tail=((19, 3), (19, -5), (19, -11), (20, -16), (23, -18)), tail_r=(5.4, 4.6))


def between(a, b, t):
    """The pose [t] of the way from [a] to [b], eased at both ends."""
    t = t * t * (3 - 2 * t)

    def mix(p, q):
        if isinstance(p, tuple):
            return tuple(mix(i, j) for i, j in zip(p, q))
        return p + (q - p) * t

    nums = {k: mix(getattr(a, k), getattr(b, k))
            for k in ("rump", "chest", "rump_r", "chest_r", "head", "feet", "tail", "tail_r", "level")}
    return replace(a if t < 0.5 else b, **nums)


def steps(a, b, n):
    return [between(a, b, (i + 1) / (n + 1)) for i in range(n)]


FRAMES = [
    *[walking(i) for i in range(WALK)],
    STAND,
    replace(STAND, eyes="half"),
    CROUCH,
    replace(CROUCH, eyes="half"),
    LEAP,
    FALL,
    BOW,
    SWISH,
    SIT,
    replace(SIT, eyes="shut", paw=(42, 19)),
    replace(SIT, eyes="shut", paw=(43, 23), head=(27, 18)),
    *steps(STAND, CROUCH, LOWER),
    *steps(CROUCH, CURLED, CURL),
    CURLED,
]


def sheet():
    img = Image.new("RGBA", (CW * len(FRAMES), CH), (0, 0, 0, 0))
    px = img.load()
    for i, pose in enumerate(FRAMES):
        for (x, y), tone in frame(pose).items():
            if 0 <= x + X0 < CW and 0 <= y < CH:
                px[i * CW + x + X0, y] = cat.PAL[tone]
    return img


if __name__ == "__main__":
    cat.PAL = {k: cat.hexa(v) for k, v in cat.PAL.items()}
    img = sheet()
    img.save(cat.ROOT / "assets/images/room_cat_moves.png")
    if "--big" in sys.argv:
        out = sys.argv[sys.argv.index("--big") + 1]
        cols = 8
        rows = math.ceil(len(FRAMES) / cols)
        big = Image.new("RGBA", (CW * cols, CH * rows), (208, 168, 117, 255))
        for i in range(len(FRAMES)):
            big.alpha_composite(img.crop((i * CW, 0, (i + 1) * CW, CH)), (i % cols * CW, i // cols * CH))
        big.resize((big.width * 4, big.height * 4), Image.NEAREST).save(out)
