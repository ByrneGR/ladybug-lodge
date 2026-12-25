"""Scout's flight in and out of the jar, acted. A study.

    .venv/bin/python art/studies/scout_visit/flight.py

The two flights of her visit, played by the puppet (`puppet.py`): she
comes in over the sea and lands on the sill, then (a cut) lifts off the
moss and leaves. Each flight is a [Show]: a path through the air ([keys]),
and what she and the dragonfly are doing along it ([Show.acting], each
part keyed by the second). Stepped a frame at a time ([Show.frames]), so
what trails her (tail, scarf, antennae, basket, her own seat) follows on
springs and chains and settles late.

The performance, in the order it's seen:

- **In.** Far off she's low over the reins, legs tucked, wings a blur. She
  banks round over the hills. Coming in she sits up and sees the jar, and
  smiles. Over the sill she hauls back: she leans away, the dragonfly's
  head comes up, its legs reach down and forward and its wings slow to
  big beats. It touches, sinks on its legs and comes back up; she's thrown
  forward a beat later and rocks back, her antennae whipping; the basket
  jolts; the tail drops last. The wings beat three times, slower, and fold.
  The dragonfly blinks and shakes its head; she breathes out and looks down
  at the garden.
- **Out.** She gathers the reins and leans in; the dragonfly ducks and
  blinks. Its wings open and beat, slow then fast, and it crouches. It
  springs: she's left behind a moment, head back, then catches up. It
  hangs there while its legs fold away and she takes a last look out at
  you. Then she drops over the reins and they're gone, quick, stretched
  along their way, shrinking over the sea.

Writes `flight.gif` and `flight_sheet.png` (stills through both flights)
beside this file.
"""

import math
from pathlib import Path

from PIL import Image, ImageDraw

import puppet as U

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
FPS, ZOOM = 25, 2
VIEW = (352, 300)
STRIP = 40
WINDOW = (40, 0, 312, 150)
SILL, MOSS = 158, 264
# Her art's point she's placed by (the middle of her painting), and how
# far under it her dragonfly's feet are.
ANCHOR = (U.PAD[0] + 75, U.PAD[1] + 61)
FEET_UNDER = U.FEET - 61

ART = Image.open(ROOT / "assets/images/terrarium.png").convert("RGBA").crop(
    (0, 0, *VIEW)
)


def smooth(k):
    k = min(1.0, max(0.0, k))
    return k * k * (3 - 2 * k)


def keyed(keys, t):
    """The value of [keys] ((second, value) pairs) at [t], eased between."""
    if t <= keys[0][0]:
        return keys[0][1]
    for (t0, v0), (t1, v1) in zip(keys, keys[1:]):
        if t <= t1:
            return v0 + (v1 - v0) * smooth((t - t0) / (t1 - t0))
    return keys[-1][1]


def stepped(keys, t):
    """The last of [keys]' values at or before [t]."""
    value = keys[0][1]
    for at, v in keys:
        if t >= at:
            value = v
    return value


def spline(keys, t, i):
    if t <= keys[0][0]:
        return keys[0][i]
    if t >= keys[-1][0]:
        return keys[-1][i]
    n = next(j for j in range(len(keys) - 1) if keys[j + 1][0] >= t)
    p0 = keys[max(n - 1, 0)][i]
    p1, p2 = keys[n][i], keys[n + 1][i]
    p3 = keys[min(n + 2, len(keys) - 1)][i]
    k = (t - keys[n][0]) / (keys[n + 1][0] - keys[n][0])
    return 0.5 * (
        2 * p1
        + (p2 - p0) * k
        + (2 * p0 - 5 * p1 + 4 * p2 - p3) * k * k
        + (3 * p1 - p0 - 3 * p2 + p3) * k**3
    )


class Show:
    """One flight: her path, and her acting along it."""

    def __init__(self, name, keys, acting, length, ground, egg, lands=None, lifts=None):
        self.name, self.keys, self.acting = name, keys, acting
        self.length, self.ground, self.egg = length, ground, egg
        # When her feet touch, or leave, the ground; None if they don't.
        self.lands, self.lifts = lands, lifts

    def place(self, t):
        """Her anchor and size at [t]. Her distance (one over her size) is
        what's eased between keys, so far off she grows slowly and up
        close fast."""
        x, y = spline(self.keys, t, 1), spline(self.keys, t, 2)
        far = [(k[0], 1 / k[3]) for k in self.keys]
        # A curve through the keys, not eased key to key: she never
        # slows at one and lurches on.
        nearest_far = min(f[1] for f in far)
        return x, y, 1 / max(nearest_far, spline(far, t, 1))

    def pace(self, t):
        """How fast she looks to be going: pixels a second over her size."""
        x, y, size = self.place(t)
        x2, y2, _ = self.place(t + 0.04)
        return math.hypot(x2 - x, y2 - y) / 0.04 / max(size, 0.2)

    def frames(self):
        """Every frame's (time, pose, placing), stepped in order so her
        tail, scarf, antennae, seat and basket follow late."""
        a = self.acting
        tail = U.Chain(7, stiff=0.3, damp=0.72, reach=3.2)
        scarf = U.Chain(5, stiff=0.42, damp=0.6, reach=1.6)
        ant, seat, basket, head = (
            # Firm: each follows a little late and stops, without swinging
            # past and back. She holds herself; she isn't hung on strings.
            U.Spring(0.4, 0.45),
            U.Spring(0.35, 0.4),
            U.Spring(0.4, 0.45),
            U.Spring(0.2, 0.74),
        )
        beat = 0.0
        out = []
        for i in range(round(self.length * FPS)):
            t = i / FPS
            x, y, size = self.place(t)
            pace = self.pace(t)
            speed = min(1.0, pace / 110)
            x2, y2, _ = self.place(t + 0.04)
            vx, vy = (x2 - x) / 0.04, (y2 - y) / 0.04

            # Her feet on the ground: she sinks on them as she lands, and
            # crouches before she springs.
            sink, grounded = 0.0, False
            if self.lands is not None and t >= self.lands:
                since = t - self.lands
                sink = 7.5 * math.exp(-since * 4.6) * abs(math.sin(since * 8.5))
                grounded = True
            if self.lifts is not None and t < self.lifts:
                sink = keyed(a["crouch"], t)
                grounded = True
            if self.lifts is not None and self.lands is not None:
                grounded = t < self.lifts or t >= self.lands

            # In the air she's never still: a slow drift in a figure of
            # eight when she hangs, and a bob with her wings.
            if not grounded:
                still = 1 - speed
                x += still * size * 3.2 * math.sin(t * 2.1)
                y += still * size * 2.4 * math.sin(t * 4.2)

            # She tips with her way, and leans into her speed: nose down
            # gathering it, nose up braking.
            gathering = (self.pace(t + 0.12) - self.pace(t - 0.12)) / 0.24 / 170
            pitch = -math.degrees(math.atan2(vy, abs(vx) + 40)) * 0.45
            pitch -= 10 * max(-1.0, min(1.0, gathering))
            # Never far nose down: a dragonfly comes down level, or flared.
            pitch = max(-8.0, min(16.0, pitch + keyed(a.get("pitch", [(0, 0)]), t)))
            if grounded:
                pitch = keyed(a.get("pitch", [(0, 0)]), t)
            # Eased toward, never snapped to: her tilt can't jump between
            # one frame and the next.
            tilt = pitch if i == 0 else tilt + (pitch - tilt) * 0.22
            pitch = tilt

            rate = keyed(a["wings"], t)
            beat += rate / FPS
            fold = keyed(a["fold"], t)

            # What follows her, in her own pixels.
            own = 1 / max(size, 0.2)
            body_y = y * own + sink
            tail.step(body_y, slope=0.25 + 1.2 * fold)
            seat_now = seat.step(sink) - sink
            scarf.step(body_y + seat_now, slope=-0.15)
            ripple = [
                r + speed * 0.9 * (n / 4) * math.sin(t * 11 - n * 0.9)
                for n, r in enumerate(scarf.rise)
            ]
            lean = 0.6 * keyed(a["lean"], t) + 0.3 * seat_now
            tip = keyed(a["tip"], t)
            # Her antennae lie back with her speed, eased.
            trail = -ant.step(2.0 * speed)
            turn = keyed(a.get("turn", [(0, 1)]), t)
            facing = 1 if turn >= 0 else -1
            lid = 0.0
            for at, long in a.get("blinks", []):
                if at <= t < at + long:
                    lid = math.sin(math.pi * (t - at) / long) ** 0.5

            # Her near hand: pulling the reins, or lifted in a wave (up
            # beside her face, swinging from the elbow).
            pull = keyed(a.get("pull", [(0, 0)]), t)
            up = keyed(a.get("wave", [(0, 0)]), t)
            hand = elbow = None
            if up > 0.02:
                # Her elbow stays put out in front of her; her forearm
                # swings up about it, and waves from it, hand loose.
                k = smooth(up)
                elbow = (103.5, 50.5)
                swing = 24 * math.sin(t * 2 * math.pi * 2.2) * k
                angle = math.radians(80 + (-68 - 80) * k + swing)
                hand = (
                    elbow[0] + 7.2 * math.cos(angle),
                    elbow[1] + 7.2 * math.sin(angle),
                )
            # Or her hand keyed to places of its own (the hand-off).
            reach = a.get("hand")
            if reach and reach[0][0] <= t <= reach[-1][0]:
                hand = (
                    keyed([(k[0], k[1][0]) for k in reach], t),
                    keyed([(k[0], k[1][1]) for k in reach], t),
                )
            pose = U.Pose(
                tail=tail.rise,
                scarf=ripple,
                antennae=-trail,
                legs=keyed(a["legs"], t),
                sink=sink,
                beat=beat,
                fold=fold,
                sweep=rate / FPS,
                nod=keyed(a["nod"], t),
                eye=stepped(a["eye"], t),
                lid=lid,
                lean=lean,
                head=(0, 0),
                tip=tip,
                face=stepped(a["face"], t),
                seat=max(-1.0, min(2.0, seat_now)),
                basket=basket.step(sink * 1.4) - sink + keyed(a.get("jolt", [(0, 0)]), t),
                egg=stepped(a["egg"], t) if "egg" in a else self.egg,
                rein=(-round(pull), -round(pull / 2)),
                hand=hand,
                elbow=elbow,
            )
            # Stretched along her way at speed; squashed as she lands.
            stretch = 0.07 * smooth((pace - 90) / 160)
            if self.lands is not None and 0 <= t - self.lands < 0.24:
                stretch = -0.07 * math.sin(math.pi * (t - self.lands) / 0.24)
            if self.lifts is not None and 0 <= t - self.lifts < 0.2:
                stretch = -0.06 * (1 - (t - self.lifts) / 0.2)
            out.append(
                (
                    t,
                    pose,
                    dict(
                        at=(x, y + sink * size),
                        size=size,
                        pitch=pitch,
                        turn=turn,
                        stretch=stretch,
                        air=0 if grounded else 1,
                    ),
                )
            )
        return out


def picture(pose, placing):
    """Her drawn for [pose] and placed, at the screen's size ([ZOOM] screen
    pixels to one of the jar's): her picture, and where its anchor is in
    it. At her full size she's whole pixels, crisp; smaller (out past the
    window) she's scaled smoothly from her art four times its size, so she
    stays clear at every size instead of dropping pixels."""
    img = U.draw(pose)
    ax, ay = ANCHOR
    turn, size = placing["turn"], placing["size"]
    wide = max(0.12, abs(turn)) * (1 + placing["stretch"])
    tall = 1 - placing["stretch"]
    if turn < 0:
        img = img.transpose(Image.Transpose.FLIP_LEFT_RIGHT)
        ax = img.width - 1 - ax
    pitch = placing["pitch"] * (1 if turn >= 0 else -1)
    if size >= 0.995:
        if round(pitch):
            img = U.turned(img, round(pitch), (ax, ay))
        if abs(wide - 1) > 0.004 or abs(tall - 1) > 0.004:
            w, h = round(img.width * wide), round(img.height * tall)
            ax, ay = ax * w / img.width, ay * h / img.height
            img = img.resize((w, h), Image.NEAREST)
        img = img.resize((img.width * ZOOM, img.height * ZOOM), Image.NEAREST)
        return img, (ax * ZOOM, ay * ZOOM)
    k = 4
    big = img.resize((img.width * k, img.height * k), Image.NEAREST).convert("RGBa")
    if abs(pitch) > 0.3:
        big = big.rotate(
            pitch, resample=Image.BICUBIC, center=(ax * k + k / 2, ay * k + k / 2)
        )
    w = max(3, round(img.width * wide * size * ZOOM))
    h = max(3, round(img.height * tall * size * ZOOM))
    small = big.resize((w, h), Image.LANCZOS).convert("RGBA")
    return small, (ax * w / img.width, ay * h / img.height)


def shadow(frame, placing, ground):
    """Her shadow on the sill or moss under her, darker and tighter the
    nearer she is to it. None far off or outside."""
    if placing["size"] < 0.85:
        return
    x, y = placing["at"]
    height = max(0.0, (ground - FEET_UNDER) - y)
    k = 1 - min(1.0, height / 70)
    if k <= 0:
        return
    half = round(36 + 16 * (1 - k))
    layer = Image.new("RGBA", frame.size)
    z = ZOOM
    ImageDraw.Draw(layer).ellipse(
        [(x - half - 6) * z, (ground - 4) * z, (x + half - 6) * z, (ground + 4) * z],
        fill=(30, 40, 20, round(110 * k)),
    )
    frame.alpha_composite(layer)


BACK = ART.resize((VIEW[0] * ZOOM, VIEW[1] * ZOOM), Image.NEAREST)


def draw_frame(show, t, pose, placing, clock=None):
    z = ZOOM
    frame = BACK.copy()
    img, anchor = picture(pose, placing)
    layer = Image.new("RGBA", frame.size)
    x, y = placing["at"]
    layer.alpha_composite(img, (round(x * z - anchor[0]), round(y * z - anchor[1])))
    size = placing["size"]
    if size < 0.9:
        # Still out past the glass: behind the window's frame (she's
        # wholly inside its opening by the time she's this near, so
        # nothing pops), and hazed toward the sky far off, so she comes
        # out of the view.
        box = tuple(v * z for v in WINDOW)
        clip = Image.new("RGBA", frame.size)
        clip.paste(layer.crop(box), box[:2])
        layer = clip
        haze = round(150 * (1 - smooth((size - 0.05) / 0.4)))
        if haze:
            tint = Image.new("RGBA", frame.size, (150, 200, 235, 0))
            tint.putalpha(layer.getchannel("A").point(lambda a: haze * a // 255))
            layer.alpha_composite(tint)
    ground = show.ground(t) if callable(show.ground) else show.ground
    shadow(frame, placing, ground)
    frame.alpha_composite(layer)
    # Dust kicked up as her feet touch, or push off.
    for at in (show.lands, show.lifts):
        if at is not None and 0 <= t - at < 0.5:
            k = (t - at) / 0.5
            d = ImageDraw.Draw(frame)
            for i in range(8):
                dx = (i - 3.5) * (5 + 15 * k) - 6
                dy = -9 * math.sin(math.pi * k) * (1 - abs(i - 3.5) / 5)
                floor = show.ground(at) if callable(show.ground) else show.ground
                px, py = (x + dx) * z, (floor + dy) * z
                d.rectangle([px, py, px + z * 2 - 1, py + z * 2 - 1], fill=(250, 240, 210, 255))
    out = Image.new("RGBA", (frame.width, frame.height + STRIP), (38, 26, 22, 255))
    out.paste(frame, (0, 0))
    o = ImageDraw.Draw(out)
    o.text((14, frame.height + 9), show.name, fill=(250, 236, 200, 255), font_size=20)
    o.text(
        (frame.width - 70, frame.height + 9),
        f"{t if clock is None else clock:4.1f}s",
        fill=(200, 180, 150, 255),
        font_size=20,
    )
    return out


ON_SILL = (150, SILL - FEET_UNDER)
ON_MOSS = (150, MOSS - FEET_UNDER)
TOUCH = 8.1

FLY_IN = Show(
    "Flying in",
    # (second, x, y, size)
    [
        (0.0, 318, 74, 0.05),
        (1.7, 236, 62, 0.075),
        (3.1, 132, 78, 0.12),
        (4.0, 74, 96, 0.19),  # The turn, over the hills.
        (4.9, 84, 70, 0.33),
        (5.9, 118, 50, 0.62),
        (6.7, 144, 58, 0.92),  # Through the window.
        (7.4, 152, ON_SILL[1] - 20, 1.0),  # Hauled back, over the sill.
        (TOUCH, 150, ON_SILL[1], 1.0),
    ],
    dict(
        turn=[(0, -1), (3.75, -1), (4.2, 1)],
        # Low over the reins; up as she sees the jar; hauling back; thrown
        # forward on landing (her seat's spring does that), then easy.
        lean=[(0, 4), (5.4, 4), (6.0, 0.5), (6.8, 0), (7.4, -4.5), (TOUCH, -2), (8.6, 0), (10, 0)],
        tip=[(0, 7), (5.4, 7), (6.0, -5), (6.8, -3), (7.4, -9), (TOUCH, 2), (8.7, 0), (9.6, 5), (10.4, 4)],
        face=[(0, "ahead"), (5.75, "open"), (7.1, "ahead"), (8.55, "soft"), (9.5, "down")],
        nod=[(0, 3), (6.6, 3), (7.3, -9), (TOUCH, 2), (8.5, 0), (9.0, 6), (9.15, -5), (9.3, 5), (9.5, 0)],
        eye=[(0, (0, 0)), (6.9, (0, 2)), (8.4, (0, 0)), (9.6, (-1, 1))],
        blinks=[(5.5, 0.16), (TOUCH + 0.05, 0.3), (8.85, 0.16)],
        legs=[(0, 0), (6.6, 0), (7.35, 2), (TOUCH - 0.1, 2.6), (TOUCH, 3)],
        wings=[(0, 12), (6.7, 12), (7.3, 6.5), (TOUCH, 6), (8.5, 3), (9.0, 1.6), (9.3, 0)],
        fold=[(0, 0), (8.9, 0), (9.5, 1)],
        # She hauls the reins back over the sill, and eases them.
        pull=[(0, 0), (6.9, 0), (7.35, 3), (TOUCH, 2), (8.7, 0)],
        # The flare: nose up as she brakes over the sill, level as she
        # touches.
        pitch=[(0, 0), (6.5, 0), (7.3, 14), (TOUCH - 0.1, 6), (TOUCH + 0.25, 0)],
    ),
    length=10.6,
    ground=SILL,
    egg=True,
    lands=TOUCH,
)

# No turn in the air: she has one painted side, so a turn could only be
# that picture flipped through edge-on, which reads as a card spinning.
# She comes in from the left instead, facing her way the whole flight: a
# long swoop out of the hills, dipping, then up and over the sill.
EARLIER = 1.6


def _sooner(keys):
    return [(max(0.0, k[0] - EARLIER), *k[1:]) for k in keys]


FLY_IN.acting = {
    part: _sooner(keys) for part, keys in FLY_IN.acting.items() if part != "turn"
}
FLY_IN.lands = TOUCH - EARLIER
FLY_IN.length -= EARLIER
FLY_IN.keys = [
    (0.0, 46, 90, 0.05),
    (1.4, 58, 98, 0.1),
    (2.4, 70, 94, 0.19),
    (3.3, 86, 72, 0.33),
    (4.3, 118, 50, 0.62),
    (5.1, 144, 58, 0.92),  # Through the window.
    (5.8, 152, ON_SILL[1] - 20, 1.0),  # Hauled back, over the sill.
    (FLY_IN.lands, 150, ON_SILL[1], 1.0),
]

HOP_LIFT, HOP_LAND = 1.3, 3.1

HOP = Show(
    "Hopping down",
    [
        (0.0, ON_SILL[0], ON_SILL[1], 1.0),
        (HOP_LIFT, ON_SILL[0], ON_SILL[1], 1.0),
        (HOP_LIFT + 0.45, ON_SILL[0] + 6, ON_SILL[1] - 14, 1.0),
        (HOP_LIFT + 1.0, ON_SILL[0] + 12, ON_SILL[1] + 30, 1.0),
        (HOP_LAND - 0.4, ON_MOSS[0] + 6, ON_MOSS[1] - 22, 1.0),
        (HOP_LAND, ON_MOSS[0], ON_MOSS[1], 1.0),
    ],
    dict(
        lean=[(0, 0), (0.5, 2), (HOP_LIFT, 2), (HOP_LIFT + 0.5, 0), (HOP_LAND - 0.2, -3), (HOP_LAND + 0.5, 0)],
        tip=[(0, 4), (0.5, 6), (HOP_LIFT + 0.2, -5), (HOP_LAND - 0.2, 6), (HOP_LAND + 0.7, 0)],
        face=[(0, "down"), (HOP_LIFT + 0.1, "ahead"), (HOP_LAND + 0.5, "soft")],
        nod=[(0, 0), (0.5, 6), (HOP_LIFT, 7), (HOP_LIFT + 0.3, -5), (HOP_LAND - 0.2, 5), (HOP_LAND + 0.6, 0)],
        eye=[(0, (-1, 1)), (0.4, (0, 2)), (HOP_LAND + 0.5, (0, 0))],
        blinks=[(0.45, 0.16), (HOP_LAND + 0.05, 0.28)],
        legs=[(0, 3), (HOP_LIFT, 3), (HOP_LIFT + 0.25, 1.3), (HOP_LAND - 0.4, 2), (HOP_LAND - 0.08, 2.6), (HOP_LAND, 3)],
        crouch=[(0, 0), (0.6, 1), (HOP_LIFT - 0.12, 4), (HOP_LIFT, 4)],
        wings=[(0, 0), (0.5, 0), (0.7, 3), (HOP_LIFT - 0.1, 9), (HOP_LAND, 7), (HOP_LAND + 0.4, 3), (HOP_LAND + 0.8, 0)],
        fold=[(0, 1), (0.3, 1), (0.65, 0), (HOP_LAND + 0.5, 0), (HOP_LAND + 1.0, 1)],
        pitch=[(0, 0), (HOP_LIFT, 0), (HOP_LIFT + 0.3, 4), (HOP_LAND - 0.35, 10), (HOP_LAND + 0.2, 0)],
    ),
    length=HOP_LAND + 1.6,
    ground=lambda t: SILL if t < HOP_LIFT + 0.6 else MOSS,
    egg=True,
    lifts=HOP_LIFT,
    lands=HOP_LAND,
)

LIFT = 1.5

FLY_OUT = Show(
    "Flying out",
    [
        (0.0, ON_MOSS[0], ON_MOSS[1], 1.0),
        (LIFT, ON_MOSS[0], ON_MOSS[1], 1.0),
        (LIFT + 0.55, ON_MOSS[0] + 3, ON_MOSS[1] - 30, 1.0),  # Up.
        (LIFT + 1.5, ON_MOSS[0] + 8, ON_MOSS[1] - 38, 1.0),  # She hangs,
        (LIFT + 2.5, ON_MOSS[0] + 7, ON_MOSS[1] - 36, 1.0),  # and waves.
        (LIFT + 3.0, ON_MOSS[0] + 4, ON_MOSS[1] - 33, 1.0),  # Back a touch.
        (LIFT + 3.7, 204, 92, 0.8),  # And away, through the window.
        (LIFT + 4.3, 236, 60, 0.5),
        (LIFT + 5.3, 264, 58, 0.26),
        (LIFT + 6.5, 288, 70, 0.13),
        (LIFT + 8.2, 320, 74, 0.05),
    ],
    dict(
        # She gathers the reins and leans in; left behind at the spring
        # (her seat's spring); a last look; then down over the reins.
        lean=[(0, 0), (0.5, 2.5), (LIFT, 2), (LIFT + 0.6, 0), (LIFT + 2.6, -1), (LIFT + 3.0, 5), (20, 4)],
        tip=[(0, 0), (0.5, 6), (LIFT, 5), (LIFT + 0.25, -7), (LIFT + 0.9, -2), (LIFT + 2.7, -4), (LIFT + 3.05, 8), (20, 7)],
        face=[(0, "soft"), (0.35, "ahead"), (LIFT + 0.7, "open"), (LIFT + 1.0, "happy"), (LIFT + 2.75, "ahead")],
        nod=[(0, 0), (0.45, 7), (0.9, 5), (LIFT, 8), (LIFT + 0.3, -7), (LIFT + 1.0, 0), (LIFT + 2.9, 6), (20, 3)],
        eye=[(0, (0, 0)), (0.4, (1, 1)), (LIFT + 0.4, (0, -1)), (LIFT + 1.0, (0, 0))],
        blinks=[(0.5, 0.2), (LIFT + 1.1, 0.14)],
        legs=[(0, 3), (LIFT, 3), (LIFT + 0.3, 1.4), (LIFT + 1.3, 1), (LIFT + 2.9, 0)],
        crouch=[(0, 0), (0.5, 1), (1.0, 2), (LIFT - 0.12, 4.5), (LIFT, 4.5)],
        pitch=[(0, 0), (LIFT - 0.3, 0), (LIFT, 3), (LIFT + 0.4, 0)],
        wings=[(0, 0), (0.55, 0), (0.75, 2), (1.1, 5), (LIFT - 0.1, 10), (LIFT + 0.6, 12), (20, 12)],
        fold=[(0, 1), (0.3, 1), (0.7, 0)],
        # She gathers the reins; then, hanging there, a wave goodbye.
        pull=[(0, 0), (0.3, 0), (0.6, 2), (LIFT + 0.3, 2), (LIFT + 0.6, 0)],
        wave=[(0, 0), (LIFT + 0.75, 0), (LIFT + 1.05, 1), (LIFT + 2.5, 1), (LIFT + 2.8, 0)],
    ),
    length=LIFT + 8.6,
    ground=MOSS,
    egg=False,
    lifts=LIFT,
)


def sheet():
    """Stills through both flights, to read the acting pose by pose."""
    picks = [
        (FLY_IN, [0.5, 1.5, 2.4, 3.0, 3.6, 4.2, 4.8, 5.4, 5.9, 6.54, 6.8, 8.4]),
        (HOP, [0.5, 1.2, 1.4, 1.7, 2.0, 2.3, 2.6, 2.9, 3.14, 3.3, 3.7, 4.4]),
        (FLY_OUT, [0.0, 0.5, 1.0, 1.45, 1.62, 1.8, 2.3, 2.8, 3.3, 3.6, 4.0, 4.6]),
    ]
    cell = (VIEW[0], VIEW[1] + STRIP // ZOOM)
    out = Image.new("RGB", (cell[0] * 6, cell[1] * 6))
    n = 0
    for show, times in picks:
        frames = show.frames()
        for t in times:
            _, pose, placing = frames[min(len(frames) - 1, round(t * FPS))]
            img = draw_frame(show, t, pose, placing).convert("RGB")
            out.paste(img.resize(cell, Image.LANCZOS), ((n % 6) * cell[0], (n // 6) * cell[1]))
            n += 1
    out.save(HERE / "flight_sheet.png")


def main():
    sheet()
    raw = []
    clock = 0.0
    for show in (FLY_IN, HOP, FLY_OUT):
        for t, pose, placing in show.frames():
            raw.append(draw_frame(show, t, pose, placing, clock + t).convert("RGB"))
        clock += show.length
    # A breath of empty sky before it loops.
    raw.extend([raw[-1]] * FPS)
    palette = raw[round(8 * FPS)].quantize(colors=255, dither=Image.Dither.NONE)
    frames = [f.quantize(palette=palette, dither=Image.Dither.NONE) for f in raw]
    frames[0].save(
        HERE / "flight.gif",
        save_all=True,
        append_images=frames[1:],
        duration=1000 // FPS,
        loop=0,
        optimize=True,
    )


if __name__ == "__main__":
    import sys

    sheet() if "--sheet" in sys.argv else main()
