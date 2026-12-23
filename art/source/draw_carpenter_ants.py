"""Draws the carpenter ants, the pair who come to build the jar's things,
from data, on the palette, at fine pixels, after their mockup
(`art/source/ant_pair_reference.webp`; `art/studies/ant_pair/first_pass.py`
traced it at this size first).

    python art/source/draw_carpenter_ants.py

Two of them (`CREW`, a manifest each in `assets/content/visitors/`), one
uniform, opposite builds:

- **Randy** (`RANDY`), short and round (64 pixels tall, the ladybug's own
  height): a big head with a keen grin and set brows, sage bib overalls with
  gold-buckled straps over a sage shirt, round baggy trousers, a belt with
  two gold pouches (pencils in one), a hand on his hip and a gold mallet.
- **Chip** (`CHIP`), tall and lanky (86 tall): a long neck, a bashful smile
  and worried brows, a sage jumpsuit with a collar, a button line, a chest
  pocket, a cargo pocket and a gold knee patch, rolled cuffs, a gold pouch on
  his belt and a handsaw. He scratches his head now and then.

Both are maroon ants (chitin and shell reds) with cream faces, eyes in the
ladybug's style (`EYES_5`, both of them: set wholly on the cream of
the face, never over the hood), a gold hard hat with the antennae coming up
through grommets, pink ball tips on them, a gaster peeking out behind, and
brown work boots.

Each is built from shapes, back to front, each with its own outline
(`Figure.blob`, `Figure.capsule`), shaded as domes lit from the upper left
whichever way it faces (`lit`), and stamped with its face (`Face`, hand
drawn, the eyes kept unmirrored so their shine stays on the sun's side).
A pose (`Pose`) says where its arms reach, how its feet step, how it bobs,
which face it makes (`MOODS`) and which way its tool points; its head may
lean forward or back of its body, and little extras may pop up round it
(`EXTRAS`: sweat, stars, a note). Randy hits his thumb now and then, and
Chip sneezes and gets his saw stuck, tugs it free and stares as it twangs (their manifests'
`fidgets`).

Its frames are its manifest's `frames` (`sync_frames` lists any new pose
there), up to `COLUMNS` to a row, facing right, then rows of the same facing left: drawn again mirrored and shaded afresh, so its light stays on
the sun's side. Then the same rows again wearing a headlamp strapped
round the hard hat (`headlamp`), for coming in at night. Writes
`art/source/visitor_<id>.png` and, laid out the same, its parts
(`visitor_<id>_parts.png`: each pixel's part, `PARTS`, as a gray level);
`art/pipeline/build_visitors.py` makes the maps. Also writes where each
frame's lamp is and which way it shines, for its light
(`lib/world/headlamp_spots.dart`). Rerun both after changing it.
"""

from __future__ import annotations

import json
import math
import re
from concurrent.futures import ProcessPoolExecutor
from dataclasses import dataclass, replace
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
PAL = {c["name"]: c["hex"] for c in json.load(open(ROOT / "art/palette/palette.json"))["colors"]}

# Each pixel's part, for the maps (`build_visitors.py` reads the same list).
PARTS = ["none", "gaster", "thorax", "head", "hat", "leg", "hammer", "mark", "outline", "pants", "lens"]

LIGHT = (-0.55, -0.65, 0.52)
OUTLINE = "chitin0"

# Ramps, dark to light.
MAROON = ["chitin1", "shell0", "shell1", "coral0"]
SAGE = ["sage0", "sage1", "sage2", "sage3"]
CUFF = ["sage1", "sage2", "sage3"]
GOLD = ["bark8", "bark12", "bark13", "bark16"]
CREAM = ["cream0", "cream1", "cream2", "cream3"]
BOOT = ["wood4", "wood8", "wood13", "wood15"]
PINK = ["coral0", "coral1", "blush0", "blush1"]
PANEL = ["bark13", "bark16", "cream2", "cream3"]

# The face's pieces: an eye in the ladybug's style, recolored ("k" its
# iris, "h" its deep red, "o" its pink glow, "F" its shine), open, closed
# happy, shut, squeezed tight (`squeeze`: a ">" for the near eye as drawn
# facing right, mirrored for the other, so both point in), wide (`wide`:
# startled; the open eye with its shine shrunk to a pinpoint) and half-lidded (`squint`: focused, or
# about to sneeze), at two sizes. The ladybug's 7 x 9 eye is about 0.29 of
# its face's width and 0.5 of its height; an ant's face is smaller under
# its hat, so its eyes are too, keeping those shares (`Face.eye`).
EYES_6 = {
    "open": [
        ".KKKK.",
        "KkFFkK",
        "KkFFkK",
        "KkkkhK",
        "KhhhhK",
        "KhoFhK",
        ".KooK.",
        "..KK..",
    ],
    "happy": [
        "......",
        "......",
        ".KKKK.",
        "K....K",
        "......",
        "......",
        "......",
        "......",
    ],
    "blink": [
        "......",
        "......",
        "......",
        "......",
        ".KKKK.",
        "..hh..",
        "......",
        "......",
    ],
    "squeeze": [
        "......",
        "K.....",
        ".KK...",
        "...KK.",
        ".KK...",
        "K.....",
        "......",
        "......",
    ],
    "wide": [
        ".KKKK.",
        "KFkkkK",
        "KkkkkK",
        "KkkkhK",
        "KhhhhK",
        "KhoohK",
        ".KooK.",
        "..KK..",
    ],
    "squint": [
        "......",
        "......",
        "......",
        "KKKKKK",
        "KkkFkK",
        "KhhohK",
        ".KKKK.",
        "......",
    ],
}
EYES_5 = {
    "open": [
        ".KKK.",
        "KFFkK",
        "KFkkK",
        "KkkhK",
        "KhhhK",
        "KooFK",
        ".KKK.",
    ],
    "happy": [
        ".....",
        ".....",
        ".KKK.",
        "K...K",
        ".....",
        ".....",
        ".....",
    ],
    "blink": [
        ".....",
        ".....",
        ".....",
        ".KKK.",
        "..h..",
        ".....",
        ".....",
    ],
    "squeeze": [
        ".....",
        "K....",
        ".KK..",
        "...K.",
        ".KK..",
        "K....",
        ".....",
    ],
    "wide": [
        ".KKK.",
        "KFkkK",
        "KkkkK",
        "KkkhK",
        "KhhhK",
        "KhohK",
        ".KKK.",
    ],
    "squint": [
        ".....",
        ".....",
        "KKKKK",
        "KkFkK",
        "KhohK",
        ".KKK.",
        ".....",
    ],
    # Eyes down on the work, the lids lowered over them.
    "down": [
        ".....",
        ".....",
        ".....",
        "KKKKK",
        "KkkkK",
        "KhShK",
        ".KKK.",
    ],
    # Set on it: the lid slanting down to the nose (as the near eye;
    # the far one's mirrored), and worried, slanting the other way.
    "glare": [
        ".....",
        "KK...",
        "KKKK.",
        "KkSKK",
        "KkkhK",
        "KhohK",
        ".KKK.",
    ],
    "sad": [
        ".....",
        "...KK",
        ".KKKK",
        "KKSkK",
        "KkkhK",
        "KhohK",
        ".KKK.",
    ],
    # A look out of the corner of its eyes, the white showing: ahead
    # (`side`) or behind it (`back`), both the same way (`SAME_WAY`).
    "side": [
        ".....",
        "KKKKK",
        "KwkkK",
        "KwkSK",
        "KwkhK",
        ".KKK.",
        ".....",
    ],
    "back": [
        ".....",
        "KKKKK",
        "KkkwK",
        "KSkwK",
        "KhkwK",
        ".KKK.",
        ".....",
    ],
    # Shining with delight, and shut soft, the lashes curling down.
    "sparkle": [
        ".KKK.",
        "KFFkK",
        "KFkkK",
        "KkkFK",
        "KhohK",
        "KoFoK",
        ".KKK.",
    ],
    "soft": [
        ".....",
        ".....",
        ".....",
        "K...K",
        ".KKK.",
        ".....",
        ".....",
    ],
}
# Eyes that both look the one way, rather than each mirroring the other.
SAME_WAY = ("side", "back")
FACE_KEY = {
    "K": "chitin0",
    "k": "chitin1",
    "h": "shell0",
    "o": "coral0",
    "F": "cream3",
    # A shine in the middle of an eye, and the white of one: mirrored with
    # it, so a slanting lid or a look aside reads the right way round.
    "S": "cream3",
    "w": "cream3",
    "d": "shell0",
    "p": "blush0",
    "b": "blush0",
    "B": "blush1",
    "G": "rock2",
    "g": "rock6",
    "M": "room20",
    "m": "room51",
    "n": "room65",
}

# Each mood: its brows-and-mouth map, then each eye (the near one as drawn
# facing right first). A face without the mood's map uses its rest map.
MOODS = {
    "rest": ("rest", "open", "open"),
    "blink": ("rest", "blink", "blink"),
    "happy": ("happy", "happy", "happy"),
    # Putting his back into it, and the mallet landing.
    "grit": ("grit", "squeeze", "squeeze"),
    "hup": ("happy", "squeeze", "squeeze"),
    # Hit his thumb, and blowing on it.
    "ouch": ("ouch", "squeeze", "squeeze"),
    "blow": ("blow", "squint", "squint"),
    # A wink and a grin, and whistling while he leans on his mallet.
    "wink": ("happy", "open", "happy"),
    "whistle": ("whistle", "happy", "happy"),
    # Tongue out, measuring; startled, bonked, sheepish, puzzled.
    "focus": ("focus", "squint", "squint"),
    "surprised": ("surprised", "wide", "wide"),
    "bonk": ("bonk", "squeeze", "squeeze"),
    "sheepish": ("sheepish", "happy", "happy"),
    "puzzled": ("puzzled", "open", "open"),
    "dizzy": ("bonk", "wide", "wide"),
    # A sneeze coming on, and coming.
    "ahh": ("ahh", "squint", "squint"),
    "ahh2": ("ahh2", "blink", "blink"),
    "choo": ("choo", "squeeze", "squeeze"),
    # Randy caught out: brows knitted, a grumbling "hmph" under his
    # mustache. Chip shy: eyes down, a small smile.
    "oops": ("oops", "open", "open"),
    "shy": ("sheepish", "blink", "blink"),
    # Randy pleased, in his way: a small smile under the mustache, his
    # eyes half shut.
    "content": ("happy", "blink", "blink"),
    # ---- Acting: the eyes on what it's doing, the brows and mouth on how
    # it feels about it. Set on the work and putting its back into it,
    # eyes open on the mark; sizing it up with one eye shut.
    "set": ("set", "glare", "glare"),
    "strain": ("strain", "glare", "glare"),
    "aim": ("aim", "open", "squeeze"),
    "heave": ("wince", "squeeze", "squeeze"),
    "intent": ("intent", "down", "down"),
    # Bracing for it, one eye peeking; it's over; let a breath go.
    "wince": ("wince", "squeeze", "sad"),
    "jolt": ("jolt", "wide", "wide"),
    "relief": ("relief", "soft", "soft"),
    "nervous": ("nervous", "sad", "sad"),
    # Out of the corner of its eye, ahead or behind.
    "glance": ("glance", "side", "side"),
    "glanceback": ("glance", "back", "back"),
    # Delight, from a smirk to beaming; quiet pride.
    "smirk": ("smirk", "squint", "squint"),
    "awe": ("awe", "sparkle", "sparkle"),
    "beam": ("beam", "happy", "happy"),
    "proud": ("proud", "soft", "soft"),
    "giggle": ("beam", "squeeze", "squeeze"),
    # A yawn coming, wide, and heavy eyes after.
    "yawn": ("yawn", "blink", "blink"),
    "sleepy": ("sleepy", "down", "down"),
    "shush": ("shush", "side", "side"),
    "ahhsleep": ("relief", "blink", "blink"),
    # Rattled, both eyes screwed up; then one open to see.
    "squash": ("wince", "squeeze", "squeeze"),
    "peek": ("nervous", "squeeze", "open"),
    "puffed": ("puffed", "squint", "squint"),
    "hum": ("hum", "soft", "soft"),
}


@dataclass
class Face:
    """A face: its brows and mouth for each mood (`MOODS`; maps over the
    face, `.` leaves the cream), where its eyes go on it and which eyes."""

    maps: dict[str, list[str]]
    eyes: tuple[tuple[int, int], tuple[int, int]]
    eye: dict[str, list[str]]


def mood_map(brows: list[str], mouth: list[str], w: int, h: int) -> list[str]:
    """A face's map: [brows] on its top rows, [mouth] on its bottom ones."""
    rows = brows + ["." * w] * (h - len(brows) - len(mouth)) + mouth
    assert len(rows) == h and all(len(r) == w for r in rows), rows
    return rows


def randy_map(brows, mouth, h=14):
    return mood_map(brows, mouth, 21, h)


def chip_map(brows, mouth, h=13):
    return mood_map(brows, mouth, 17, h)


# Randy's brows: bushy and a warm silver gray (`G` their shade, `g` their
# light, warm grays so they sit with his cream face and maroon hood), set
# low and flat; knitted, raised (surprised, caught out) and up for a
# whistle.
RANDY_SET = [
    ".....................",
    ".....................",
    "...ggg.........ggg...",
    "....GGGGG...GGGGG....",
]
RANDY_KNIT = [
    ".....................",
    ".....................",
    "...gg...........gg...",
    "....GGGGGG.GGGGGG....",
]
RANDY_HIGH = [
    ".....................",
    ".....................",
    "....gGGGg...gGGGg....",
    ".....................",
]

# His mustache: a warm silver walrus one (`M` its edge, `m` its fill, `n`
# its light, the room's warm grays rather than the cool stone ones) over whatever his mouth is doing, which mostly shows under it.
STACHE = [
    "......MMMMMMMMM......",
    ".....MnnmmmmmnnM.....",
    "....MmmmmMMMmmmmM....",
]
STACHE_UP = [
    ".....MMMMMMMMMMM.....",
    "....MnnmmmmmmmnnM....",
    "...MmmmM.....MmmmM...",
]

# One corner of it hitched up in a smirk, and drooping, unimpressed.
STACHE_SMIRK = [
    ".............MMMM....",
    ".......MMMMMMnnnM....",
    ".....MMnmmmmmmmM.....",
    "....MmmmmMMMMMM......",
]
STACHE_DROOP = [
    ".......MMMMMMM.......",
    ".....MMnmmmmmnMM.....",
    "....MnmmmmmmmmmnM....",
    "....MmmmM...MmmmM....",
]
# His brows acting: one cocked, both up in the middle (tender, or tired),
# and pressed right down on his eyes.
RANDY_COCK = [
    "............gGGGg....",
    "...........GG...G....",
    "...ggg...............",
    "....GGGGG............",
]
RANDY_TENDER = [
    ".......gg...gg.......",
    ".....gGG.....GGg.....",
    "....GG.........GG....",
    ".....................",
]
RANDY_PRESS = [
    ".....................",
    "...gg...........gg...",
    "...GGGG.......GGGG...",
    "......GGG...GGG......",
]

# Randy's: an older ant, gruff but kind: bushy brows set low, a walrus
# mustache, no blush; a rare small smile under it (happy), gritted teeth
# swinging, a wince when he hits his thumb, puffed cheeks blowing on it,
# a grumbling "hmph" when he's caught out (oops), a little "o" whistling.
# Randy's eyes: the small ones, but heavy-lidded open (the lid a flat
# line across, no shine on top), so he looks older and steadier.
EYES_RANDY = dict(EYES_5)
EYES_RANDY["open"] = [
    ".....",
    "KKKKK",
    "KkkkK",
    "KFkkK",
    "KkkhK",
    "KhoFK",
    ".KKK.",
]

RANDY_FACE = Face(
    maps={
        "rest": randy_map(RANDY_SET, STACHE + [".........KKK........."]),
        "happy": randy_map(RANDY_HIGH, STACHE_UP + [".......K.....K.......", "........KKKKK........"]),
        "grit": randy_map(
            RANDY_KNIT,
            STACHE + ["......KFFFFFFFK......", ".......KKKKKKK......."],
        ),
        "ouch": randy_map(
            ["....GG.......GG......", "...GGGgg...ggGGG.....", "....................."],
            STACHE + [".......KdddddK.......", "........KKKKK........"],
        ),
        "blow": randy_map(
            RANDY_SET,
            ["Bb...MMMMMMMMMMM...bB", "BB..MnnmmmmmmmnnM..BB", "bb..MmmmM.KdK.MmmM.bb", "..........KKK........"],
        ),
        "oops": randy_map(
            RANDY_KNIT,
            STACHE + [".............KKK....."],
        ),
        "surprised": randy_map(
            RANDY_HIGH,
            STACHE_UP + ["........KdddK........", ".........KKK........."],
        ),
        "whistle": randy_map(
            RANDY_HIGH,
            STACHE + ["............KdK......", "............KKK......"],
        ),
        "set": randy_map(RANDY_PRESS, STACHE_DROOP),
        "strain": randy_map(RANDY_PRESS, STACHE_UP + ["......KFFKFFKFK......", ".......KKKKKKK......."]),
        "aim": randy_map(RANDY_COCK, STACHE_SMIRK),
        "intent": randy_map(RANDY_SET, STACHE + [".........KKK........."]),
        "jolt": randy_map(RANDY_HIGH, STACHE_UP + ["........KdddK........", "........KdddK........", ".........KKK........."], 15),
        "wince": randy_map(RANDY_KNIT, STACHE_UP + ["......KFKFKFKFK......", ".......KKKKKKK......."]),
        "relief": randy_map(RANDY_TENDER, STACHE + [".........KdK.........", ".........KKK........."], 15),
        "glance": randy_map(RANDY_SET, STACHE_DROOP),
        "smirk": randy_map(RANDY_COCK, STACHE_SMIRK + ["..........KKKK......."], 14),
        "awe": randy_map(RANDY_HIGH, STACHE_UP + [".......KdddddK.......", "........KpppK........", ".........KKK........."], 15),
        "beam": randy_map(
            RANDY_HIGH,
            STACHE_UP + ["......KFFFFFFFK......", ".......KdpppdK.......", "........KKKKK........"],
            15,
        ),
        "proud": randy_map(RANDY_HIGH, STACHE_UP + [".......K.....K.......", "........KKKKK........"]),
        "yawn": randy_map(
            RANDY_TENDER,
            STACHE_UP + [".......KKKKKKK.......", ".......KdddddK.......", ".......KdpppdK.......", "........KKKKK........"],
            16,
        ),
        "sleepy": randy_map(RANDY_TENDER, STACHE + ["........KKK.........."]),
    },
    eyes=((4, 3), (12, 3)),
    eye=EYES_RANDY,
)

CHIP_WORRY = ["...KK.......KK...", ".KK...........KK."]
CHIP_HIGH = [".KKK.......KKK...", "................."]
CHIP_PRESS = [".................", ".KK...........KK.", "...KK.......KK..."]
CHIP_SMILE = ["......KKKKK......", "bB....KdppK....Bb", "bb.....KKK.....bb"]

# Chip's: brows up in the middle, worried, and a small smile; his tongue
# poking out as he measures, startled, bonked, puzzled, and a sneeze.
CHIP_FACE = Face(
    maps={
        "rest": chip_map(CHIP_WORRY, [".................", "bB....K...K....Bb", "bb.....KKK.....bb"]),
        "happy": chip_map([".................", ".KKK.......KKK..."], CHIP_SMILE),
        "sheepish": chip_map(CHIP_WORRY, CHIP_SMILE),
        "focus": chip_map(
            [".................", ".KKK.......KKK...", "....K.....K......"],
            [".................", "bB....KKKKKK...Bb", "bb........Kpp..bb"],
        ),
        "surprised": chip_map(CHIP_HIGH, [".......KKK.......", "bB....KdddK....Bb", "bb.....KKK.....bb"]),
        "bonk": chip_map(CHIP_WORRY, [".................", "bB....K.K.K....Bb", "bb.....K.K.....bb"]),
        "puzzled": chip_map(
            ["...........KK....", ".KKK.....KK......"],
            [".................", "bB.....KKK.....Bb", "bb........K....bb"],
        ),
        "ahh": chip_map(CHIP_HIGH, [".......KKK.......", "bB.....KdK.....Bb", "bb.....KKK.....bb"]),
        "ahh2": chip_map(CHIP_HIGH, ["......KKKKK......", "bB....KdddK....Bb", "bb.....KKK.....bb"]),
        "choo": chip_map(
            [".................", "..KK.......KK....", "....K.....K......"],
            ["......KKKKK......", "bB...KdddddK...Bb", "bb....KKKKK....bb"],
        ),
        "set": chip_map(CHIP_PRESS, [".................", "bB....KKKKK....Bb", "bb.............bb"]),
        "strain": chip_map(CHIP_PRESS, [".....KKKKKKK.....", "bB...KFKFKFK...Bb", "bb....KKKKK....bb"]),
        "aim": chip_map(CHIP_PRESS, [".................", "bB....KKKKK....Bb", "bb.......Kpp...bb"]),
        "intent": chip_map(
            [".................", "..KKK.....KKK....", "................."],
            [".................", "bB....KKKKK....Bb", "bb.......KppK..bb", "..........KK....."],
            14,
        ),
        "wince": chip_map(CHIP_WORRY, [".....KKKKKKK.....", "bB...KFKFKFK...Bb", "bb...KKKKKKK...bb"]),
        "jolt": chip_map(CHIP_HIGH, ["......KKKKK......", "bB....KdddK....Bb", "bb....KdddK....bb", ".......KKK......."], 14),
        "relief": chip_map(CHIP_WORRY, [".................", "bB......KKK....Bb", "bb......KdK....bb", "........KKK......"], 14),
        "nervous": chip_map(CHIP_WORRY, [".................", "bB...KK..KK....Bb", "bb.....KK..K...bb"]),
        "glance": chip_map(CHIP_HIGH, [".................", "bB.....KKKK....Bb", "bb.............bb"]),
        "smirk": chip_map(
            ["..........KKK....", "..KKK............"],
            [".................", "bB....K....KK..Bb", "bb.....KKKK....bb"],
        ),
        "awe": chip_map(CHIP_HIGH, [".....KKKKKKK.....", "bB...KdddddK...Bb", "bb....KpppK....bb", ".......KKK......."], 14),
        "beam": chip_map(CHIP_HIGH, [".....KKKKKKK.....", "bB...KFFFFFK...Bb", "bb...KdpppdK...bb", "......KKKKK......"], 14),
        "proud": chip_map([".................", ".KKK.......KKK..."], ["......K...K......", "bBB....KKK....BBb", "bbb...........bbb"]),
        "yawn": chip_map(CHIP_WORRY, ["......KKKKK......", "bB...KdddddK...Bb", "bb...KdpppdK...bb", "......KKKKK......"], 14),
        "sleepy": chip_map(CHIP_WORRY, [".................", "bB......KK.....Bb", "bb.............bb"]),
        "puffed": chip_map(CHIP_WORRY, [".................", "BBb.....KKK...bBB", "BBb.....KdK...bBB", "........KKK......"], 14),
        "hum": chip_map([".................", ".KKK.......KKK..."], [".................", "bB.....KKK.....Bb", "bb.....KdK.....bb", ".......KKK......."], 14),
        "shush": chip_map(CHIP_HIGH, [".................", "bB......KKK....Bb", "bb......KdK....bb", "........KKK......"], 14),
    },
    eyes=((2, 3), (10, 3)),
    eye=EYES_5,
)

# Little extras round a face (`Pose.extras`), each a map and whether it's
# writing that reads the same facing left (a note, a question, a bang).
EXTRA_KEY = {
    "K": "chitin0",
    "c": "dusk4",
    "C": "cream3",
    "g": "bark16",
    "G": "bark12",
    "w": "cream3",
}
EXTRAS = {
    # A bead of sweat.
    "sweat": ([".K.", "KcK", "KCK", ".K."], False),
    # A star, seen after a bonk.
    "star": ([".g.", "gGg", ".g."], False),
    "note": (["..KK.", "..K.K", "..K..", "KKK..", "KK..."], True),
    "question": (["KKK", "..K", ".K.", "...", ".K."], True),
    "bang": (["KK", "KK", "KK", "..", "KK"], True),
    # A sneeze's spray, and a puff of breath.
    "spray": (["w...w", "..w..", "w..w.", ".w..."], False),
    "puff": (["..w", ".w.", "w.w"], False),
    # Sawdust spilling from the cut.
    "dust": (["G.g..", ".g..G", "g.G.g", ".G.g."], False),
    # Wood curls flung off a drill bit, two ways as it turns.
    "curls": (["g...G", ".G.g.", "..g..", "G...."], False),
    "curls2": (["..G..", "g...g", ".G...", "...G."], False),
    # A "z", nodding off.
    "zed": (["KKK", "..K", ".K.", "KKK"], True),
    # The drill's whirr when it starts up again.
    "whirr": (["K.K.K", ".....", "K.K.K"], True),
}


def _whole(x: float) -> int:
    return math.floor(x + 0.5)


def lit(nx: float, ny: float, ramp: list[str], left: bool) -> str:
    """The ramp's color for a surface facing (nx, ny) as drawn facing right,
    lit from the upper left whichever way it faces."""
    if left:
        nx = -nx
    nz = math.sqrt(max(0.0, 1 - nx * nx - ny * ny))
    d = nx * LIGHT[0] + ny * LIGHT[1] + nz * LIGHT[2]
    i = int(round((d + 0.15) / 1.15 * (len(ramp) - 1)))
    return ramp[max(0, min(len(ramp) - 1, i))]


def leant(lean: float, hip: float, shoulder: float, y: float) -> int:
    """How far across row [y] goes, leaning [lean] at the shoulders."""
    return _whole(lean * max(0.0, min(1.0, (hip - y) / (hip - shoulder))))


class Figure:
    """One frame being drawn: shapes go on back to front, in the figure's
    own pixels (facing right), placed on the canvas at `at` and mirrored if
    it faces `left`."""

    def __init__(self, size: tuple[int, int], at: tuple[int, int], left: bool, lamp: bool = False) -> None:
        self.w, self.h = size
        self.at = at
        self.left = left
        # Whether its hat wears a headlamp, and where that is (`headlamp`):
        # its lens's middle on the canvas and which way it shines.
        self.lamp = lamp
        self.lamp_at: tuple[float, float, str] | None = None
        # Its line of action (`lean_by`): rows moved across, none at its
        # hips, all of it from its shoulders up.
        self.lean, self.hip, self.shoulder = 0.0, 1.0, 0.0
        self.color = [["" for _ in range(self.w)] for _ in range(self.h)]
        self.part = [["none" for _ in range(self.w)] for _ in range(self.h)]

    def lean_by(self, lean: float, hip: float, shoulder: float) -> None:
        """Leans what's drawn from now on [lean] pixels forward (back if
        less than 0) at its shoulders, bending up from its hips."""
        self.lean, self.hip, self.shoulder = lean, hip, shoulder

    def leant(self, y: float) -> int:
        """How far across row [y] is, leaning: whole pixels, so it bends in
        crisp steps and its head and hat move as one."""
        return leant(self.lean, self.hip, self.shoulder, y)

    def _xy(self, x: int, y: int) -> tuple[int, int]:
        x, y = x + self.at[0] + self.leant(y), y + self.at[1]
        return (self.w - 1 - x if self.left else x), y

    def put(self, x: int, y: int, name: str, what: str) -> None:
        x, y = self._xy(x, y)
        if 0 <= x < self.w and 0 <= y < self.h:
            self.color[y][x] = name
            self.part[y][x] = what

    def get(self, x: int, y: int) -> str:
        x, y = self._xy(x, y)
        if 0 <= x < self.w and 0 <= y < self.h:
            return self.part[y][x]
        return "none"

    def blob(self, cx, cy, rx, ry, ramp, what, p=2.0, keep=None, outline=True, soft=0.85) -> None:
        """A rounded shape about (cx, cy): an ellipse (p 2) or squarer (more),
        shaded as a dome, outlined a pixel out; [keep] limits it."""
        for y in range(int(cy - ry - 2), int(cy + ry + 3)):
            for x in range(int(cx - rx - 2), int(cx + rx + 3)):
                if keep and not keep(x, y):
                    continue
                u, v = (x + 0.5 - cx) / rx, (y + 0.5 - cy) / ry
                if abs(u) ** p + abs(v) ** p <= 1:
                    self.put(x, y, lit(u * soft, v * soft, ramp, self.left), what)
                elif outline:
                    uo, vo = (x + 0.5 - cx) / (rx + 1), (y + 0.5 - cy) / (ry + 1)
                    if abs(uo) ** p + abs(vo) ** p <= 1:
                        self.put(x, y, OUTLINE, "outline")

    def capsule(self, points, r, ramp, what, outline=True, soft=0.8) -> None:
        """A limb (or handle, or brim) along [points], [r] thick each side,
        rounded across and outlined a pixel out."""
        xs = [p[0] for p in points]
        ys = [p[1] for p in points]
        for y in range(int(min(ys) - r - 2), int(max(ys) + r + 3)):
            for x in range(int(min(xs) - r - 2), int(max(xs) + r + 3)):
                px, py = x + 0.5, y + 0.5
                best, near = 1e9, (px, py)
                for a, b in zip(points, points[1:]):
                    dx, dy = b[0] - a[0], b[1] - a[1]
                    n = dx * dx + dy * dy
                    t = 0 if n == 0 else max(0.0, min(1.0, ((px - a[0]) * dx + (py - a[1]) * dy) / n))
                    qx, qy = a[0] + t * dx, a[1] + t * dy
                    d = math.hypot(px - qx, py - qy)
                    if d < best:
                        best, near = d, (qx, qy)
                if best <= r:
                    nx, ny = (px - near[0]) / max(r, 0.5), (py - near[1]) / max(r, 0.5)
                    self.put(x, y, lit(nx * soft, ny * soft, ramp, self.left), what)
                elif outline and best <= r + 1:
                    self.put(x, y, OUTLINE, "outline")

    def stamp(self, grid, x0, y0, key, what="mark", unmirrored=False) -> None:
        """A hand-drawn map at (x0, y0); with [unmirrored] it reads the same
        way facing left (an eye's shine stays upper left)."""
        w = len(grid[0])
        for dy, row in enumerate(grid):
            for dx, ch in enumerate(row):
                if ch not in key:
                    continue
                sx = w - 1 - dx if unmirrored and self.left else dx
                self.put(x0 + sx, y0 + dy, key[ch], "outline" if key[ch] == OUTLINE else what)


@dataclass
class Pose:
    """One frame's pose: its near elbow and hand, its far elbow and hand,
    each foot's (dx, rows up), how far it bobs (rows down), which face,
    which way its tool points from its hand, whether its far arm is in
    front of its body, its antennae's sway and whether its near arm and tool are behind its head; how far its head
    leans forward (or back), whether its far arm comes over its body
    (Randy: `over`), with a thumb up, how long its saw's blade is, whether
    it's twanging (`wobble`), and
    its extras (name, x, y)."""

    near: tuple[tuple[float, float], tuple[float, float]]
    far: tuple[tuple[float, float], tuple[float, float]]
    feet: tuple[tuple[int, int], tuple[int, int]] = ((0, 0), (0, 0))
    bob: int = 0
    face: str = "rest"
    tool: tuple[float, float] | None = None
    far_front: bool = True
    antennae: int = 0
    behind: bool = False
    head_dx: int = 0
    over: bool = False
    thumb: bool = False
    reach: float = 17
    wobble: int = 0
    extras: tuple[tuple[str, int, int], ...] = ()
    # What's in its near hand instead of its tool (`prop`), and where
    # (for the blueprint, held in both hands: its middle), and how far its
    # knees bend crouching (Chip; Randy just bobs down), or, [knelt], Chip
    # down on one knee: his back knee on the moss, its boot's toe tucked
    # under behind him, his front shin upright under a level thigh.
    prop: str | None = None
    prop_at: tuple[float, float] | None = None
    kneel: float = 0
    knelt: bool = False
    # Its tool put away, empty-handed (walking, running): Randy's mallet
    # hanging from his belt, Chip's saw slung on his back, swinging [stowed]
    # (across a pixel down its length) with the step.
    stowed: float | None = None
    # Chip drilling instead of sawing: his drill in his near hand along
    # [drill] (its saw slung on his back), its bit turning [spin] (0 or 1,
    # its two phases; None: still, stalled).
    drill: tuple[float, float] | None = None
    spin: int | None = 0
    # The acting: how far it leans at the shoulders, bending from the hips
    # (its line of action; back if less than 0), how squashed it is (its
    # head and body wider and lower; stretched if less than 0), how far its
    # hat's off its head, left behind or jolted up, its head's nod (rows
    # down) and where on its head its face looks (across, down); and the
    # arc its mallet's swept through, blurred behind it (`smear`: the way
    # it pointed, from its hand).
    lean: float = 0
    squash: float = 0
    hat: float = 0
    nod: float = 0
    look: tuple[float, float] = (0, 0)
    smear: tuple[float, float] | None = None


def antennae(f: Figure, roots, bob: int, sway: int) -> None:
    """Elbowed antennae from the hat's grommets, out and up to pink balls."""
    for (x, y), side in zip(roots, (-1, 1)):
        y += bob
        # Off his feet they trail behind him, bent down, not off the top.
        top = 2.5 - f.at[1]
        tip = (x + side * 5 + sway, max(y - 7, top))
        elbow = (x + side * 2, max(y - 4, top + 1))
        f.capsule([(x + 0.5, y + 0.5), (elbow[0] + 0.5, elbow[1] + 0.5), (tip[0] + 0.5, tip[1] + 0.5)], 0.6, ["chitin1", "shell0"], "leg")
        f.blob(tip[0] + side * 0.5 + 0.5, tip[1] - 0.5, 1.7, 1.7, PINK, "mark")
    for x, y in roots:
        y += bob
        f.put(x, y, OUTLINE, "outline")
        f.put(x - 1, y, GOLD[0], "hat")
        f.put(x + 1, y, GOLD[0], "hat")


STRAP = "chitin1"
LENS = ["glow3", "cream2", "cream3"]


def headlamp(f: Figure, cx, cy, way: str) -> None:
    """A headlamp strapped round the hard hat above its brim: the strap
    across the dome, and the lamp on its front, a pale lens in a dark
    casing. [way] is which way the ant's turned: `side` (the lamp toward
    where it faces), `front` (toward us) or `back` (only the strap and its
    buckle show)."""
    y0 = int(cy) - 4
    for x in range(f.w):
        for y in (y0, y0 + 1):
            if f.get(x - f.at[0], y) == "hat":
                f.put(x - f.at[0], y, STRAP, "hat")
    x = cx + {"side": 6.5, "front": 0.0, "back": 0.0}[way]
    x = int(x) + 0.5
    if way == "back":
        f.blob(x, y0 + 1, 1.6, 1.4, ["room48", "room77"], "hat", p=4)
    else:
        f.blob(x, y0 + 0.5, 3.0, 3.0, ["room48", "room77"], "hat")
        for dy in range(-2, 3):
            for dx in range(-2, 3):
                if abs(dx) + abs(dy) > 3:
                    continue
                ring = max(abs(dx), abs(dy))
                f.put(int(x) + dx, y0 + dy, LENS[2 - ring], "lens")
    f.lamp_at = (x + f.at[0] + f.leant(y0), y0 + 0.5 + f.at[1], way)


def hat(f: Figure, cx, cy, rx, ry, brim, panel=False, way="side") -> None:
    """The hard hat: a dome above its brim's row, a ridge up its middle (or,
    for Chip, a pale panel at its front), and the brim, longer in front; and
    its headlamp, if [f] wears one, turned [way]."""
    f.blob(cx, cy, rx, ry, GOLD, "hat", p=2.1, keep=lambda x, y: y < cy)
    if panel:
        f.blob(cx + 1, cy - ry / 2, 3.2, ry / 2 + 0.5, PANEL, "hat", p=4, outline=False, keep=lambda x, y: y < cy)
    else:
        for y in range(int(cy - ry) + 1, int(cy) - 1):
            f.put(int(cx), y, GOLD[3] if y < cy - ry / 2 else GOLD[2], "hat")
    f.capsule([(brim[0], cy + 0.5), (brim[1], cy + 0.5)], 1.0, GOLD[:3], "hat", soft=0.9)
    if f.lamp:
        headlamp(f, cx, cy, way)


def face(f: Figure, look: Face, x0: int, y0: int, mood: str) -> None:
    """The face for [mood] (`MOODS`): its brows and mouth, then its eyes
    (a squeezed one mirrored for the far side, so both point in)."""
    grid, near, far = MOODS[mood]
    if grid not in look.maps:
        raise SystemExit(f"no {grid} map for the mood {mood}")
    f.stamp(look.maps[grid], x0, y0, FACE_KEY)
    for (ex, ey), which, side in zip(look.eyes, (near, far), (0, 1)):
        eye = look.eye[which]
        shine = any("F" in row for row in eye)
        if not shine and side == 1 and which not in SAME_WAY:
            eye = [row[::-1] for row in eye]
        f.stamp(eye, x0 + ex, y0 + ey, FACE_KEY, unmirrored=shine)


def extras(f: Figure, pose: "Pose") -> None:
    """The pose's extras (`EXTRAS`) where it puts them, bobbing with it."""
    for name, x, y in pose.extras:
        grid, writing = EXTRAS[name]
        f.stamp(grid, x, y + pose.bob, EXTRA_KEY, unmirrored=writing)


def arm(f: Figure, shoulder, elbow, hand, sleeve=0.45) -> None:
    """An arm: a sage sleeve from the shoulder [sleeve] of the way to the
    elbow, maroon on to the hand, which is a little ball."""
    mid = (shoulder[0] + (elbow[0] - shoulder[0]) * sleeve, shoulder[1] + (elbow[1] - shoulder[1]) * sleeve)
    f.capsule([mid, elbow, hand], 1.1, MAROON, "leg")
    f.capsule([shoulder, mid], 2.0, SAGE, "thorax")
    f.blob(hand[0], hand[1], 1.8, 1.8, MAROON, "leg")


def boot(f: Figure, x, y) -> None:
    """A work boot about (x, y), its toe forward (right)."""
    f.blob(x + 1, y + 0.3, 4.2, 2.4, BOOT, "leg", p=2.4)
    f.blob(x - 0.2, y - 1.6, 2.4, 2.0, BOOT, "leg")


def mallet(f: Figure, hand, way) -> None:
    """Randy's mallet: a handle from his hand along [way], a block across its end."""
    n = math.hypot(*way)
    ux, uy = way[0] / n, way[1] / n
    end = (hand[0] + ux * 9, hand[1] + uy * 9)
    f.capsule([(hand[0] - ux * 2, hand[1] - uy * 2), end], 0.8, ["bark8", "bark12", "bark13"], "hammer")
    a = (end[0] - uy * 3.5, end[1] + ux * 3.5)
    b = (end[0] + uy * 3.5, end[1] - ux * 3.5)
    f.capsule([a, b], 2.2, GOLD, "hammer", soft=0.9)


STEEL = ["room48", "room77", "room90", "room103"]
GRIP = ["wood4", "wood8", "wood13"]


def saw(f: Figure, hand, way, length=17, wobble=0) -> None:
    """Chip's handsaw from his hand along [way]: a wooden grip round his
    hand, a steel blade [length] long tapering to its tip, its spine on
    top (as drawn facing right) and its teeth along the other edge; with
    [wobble] (1 or 2, its two phases) the blade's twanging in waves."""
    n = math.hypot(*way)
    ux, uy = way[0] / n, way[1] / n
    # Across the blade, toward its teeth: the side of its way that's down.
    vx, vy = -uy, ux
    if vy < 0 or (vy == 0 and vx < 0):
        vx, vy = -vx, -vy

    def bend(t: float) -> float:
        if not wobble:
            return 0.0
        return 1.6 * (t / length) * math.sin(t / length * 2 * math.pi * 1.5 + (0 if wobble == 1 else math.pi))

    def width(t: float) -> float:
        return 6.0 - 2.6 * t / length

    x0, x1 = hand[0] - 6, hand[0] + ux * length + 8
    y0, y1 = hand[1] - 6, hand[1] + uy * length + 8
    blade = {}
    for y in range(int(min(y0, y1, hand[1] - 8)) - 8, int(max(y0, y1, hand[1] + 8)) + 8):
        for x in range(int(min(x0, x1, hand[0] - 8)) - 8, int(max(x0, x1, hand[0] + 8)) + 8):
            px, py = x + 0.5 - hand[0], y + 0.5 - hand[1]
            t = px * ux + py * uy
            sv = px * vx + py * vy - bend(t)
            if 2.0 <= t <= length and -1.0 <= sv <= width(t) - 1.0:
                blade[(x, y)] = (t, sv)
    for (x, y), (t, sv) in blade.items():
        k = (sv + 1.0) / width(t)
        f.put(x, y, STEEL[3] if k < 0.25 else STEEL[2] if k < 0.6 else STEEL[1], "hammer")
    # Its outline a pixel out, the teeth's edge a zigzag of dark.
    for (x, y), (t, sv) in list(blade.items()):
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            q = (x + dx, y + dy)
            if q in blade:
                continue
            qx, qy = q[0] + 0.5 - hand[0], q[1] + 0.5 - hand[1]
            qs = qx * vx + qy * vy - bend(qx * ux + qy * uy)
            teeth = qs > sv
            if teeth and (q[0] + q[1]) % 2 == 0:
                f.put(*q, STEEL[0], "hammer")
            elif f.get(*q) != "hammer":
                f.put(*q, OUTLINE, "outline")
    # A glint near the tip, then the wooden handle: a loop round his hand,
    # its heel sticking out behind it.
    tx, ty = hand[0] + ux * (length - 4) + vx * 0.5, hand[1] + uy * (length - 4) + vy * 0.5
    f.put(int(tx), int(ty), "room103", "hammer")
    gx, gy = hand[0] - ux * 1.5 + vx * 1.5, hand[1] - uy * 1.5 + vy * 1.5
    f.blob(gx, gy, 3.4, 3.4, GRIP, "hammer", p=2.2)
    f.capsule([(gx - ux * 2 + vx * 2.5, gy - uy * 2 + vy * 2.5), (gx - ux * 3.5 + vx * 3.5, gy - uy * 3.5 + vy * 3.5)], 1.0, GRIP, "hammer")
    f.put(int(gx + 0.3), int(gy + 0.3), "wood4", "hammer")


DRILL = ["shell1", "shell2", "shell3", "shell4"]
DARK = ["chitin0", "chitin1", "chitin2"]


def drill(f: Figure, hand, way, spin=0) -> None:
    """Chip's little red drill in his hand, pointing along [way]: its grip
    down into his hand, its body over it, a dark battery under the grip,
    a steel chuck and its bit, the bit's twist a stripe that turns with
    [spin] (0 or 1; None: still)."""
    n = math.hypot(*way)
    ux, uy = way[0] / n, way[1] / n
    # Across it, its up (as drawn facing right, the side away from the grip).
    vx, vy = uy, -ux
    if vy > 0:
        vx, vy = -vx, -vy

    def at(along, up):
        return (hand[0] + ux * along + vx * up, hand[1] + uy * along + vy * up)

    # The battery, the grip up from it through his hand, then the body.
    bx, by = at(-0.5, -3.2)
    f.blob(bx, by, 2.4, 1.6, DARK, "hammer", p=3)
    f.capsule([at(-0.3, -2), at(0.6, 3.2)], 1.3, DARK, "hammer")
    f.capsule([at(-3.5, 4.2), at(4.5, 4.2)], 2.3, DRILL, "hammer", soft=0.9)
    # A cream stripe along its side and its trigger.
    for k in range(-1, 3):
        x, y = at(k, 3.6)
        f.put(int(x), int(y), "cream2", "mark")
    tx, ty = at(1.6, 1.6)
    f.put(int(tx), int(ty), "chitin0", "outline")
    # The chuck, then the bit: a pixel line, striped as it turns.
    cx, cy = at(7.2, 4.2)
    f.blob(cx, cy, 1.5, 1.6, STEEL, "hammer")
    seen = set()
    for i in range(14):
        x, y = at(8.6 + i * 0.4, 4.2)
        q = (int(x), int(y))
        if q in seen:
            continue
        seen.add(q)
        k = len(seen)
        shine = spin is not None and (k + spin) % 2 == 0
        f.put(*q, STEEL[3] if shine else STEEL[1], "hammer")
    for q in list(seen):
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            r = (q[0] + dx, q[1] + dy)
            if r not in seen and f.get(*r) not in ("hammer", "mark"):
                f.put(*r, OUTLINE, "outline")


TAPE = ["bark12", "bark13", "bark16"]
INK = ["dusk2", "dusk4"]
PAPER = ["cream1", "cream2", "cream3"]


def prop(f: Figure, name: str, hand, at=None) -> None:
    """A little prop in a hand (`Pose.prop`): a tape measure's case, the
    tape's end tab, a pencil, a pointing finger, the blueprint (held at
    [at], `blueprint` upside down, `blueprint2` the right way up)."""
    hx, hy = hand
    if name == "tape":
        f.blob(hx + 1.5, hy - 0.5, 3.6, 3.2, TAPE, "hammer", p=2.6)
        f.blob(hx + 1.5, hy - 0.5, 1.2, 1.2, STEEL, "hammer", outline=False)
        f.put(int(hx + 5), int(hy + 1), STEEL[3], "hammer")
    elif name == "tab":
        f.capsule([(hx + 1, hy), (hx + 4, hy + 1)], 0.6, TAPE, "hammer")
    elif name == "pencil":
        f.capsule([(hx - 1, hy - 3), (hx + 2.5, hy + 2.5)], 0.7, ["bark12", "bark16"], "hammer")
        f.put(int(hx + 3), int(hy + 3), "chitin0", "outline")
    elif name in ("thumb", "up"):
        f.capsule([(hx, hy - 1.5), (hx, hy - (4.5 if name == "thumb" else 5.5))], 0.8, MAROON, "leg")
    elif name == "finger":
        f.capsule([(hx, hy), (hx + 2.5, hy + 2.5)], 0.7, MAROON, "leg")
    elif name.startswith("blueprint"):
        cx, cy = at
        w, h = 15, 11
        x0, y0 = int(cx - w / 2), int(cy - h / 2)
        for y in range(y0 - 1, y0 + h + 1):
            for x in range(x0 - 1, x0 + w + 1):
                edge = x in (x0 - 1, x0 + w) or y in (y0 - 1, y0 + h)
                if edge:
                    f.put(x, y, OUTLINE, "outline")
                else:
                    f.put(x, y, PAPER[2] if (x + y) % 5 else PAPER[1], "mark")
        # Its heading, a bar along its top (along its bottom upside down).
        up = name == "blueprint"
        bar = y0 + h - 2 if up else y0 + 1
        for x in range(x0 + 2, x0 + w - 2):
            f.put(x, bar, INK[0], "mark")
        # The trampoline drawn on it: a hoop and two legs (upside down: the
        # legs up), in blue ink.
        hoop = y0 + (5 if up else 5)
        for x in range(x0 + 2, x0 + w - 2):
            f.put(x, hoop, INK[1], "mark")
        for lx in (x0 + 3, x0 + w - 4):
            for k in range(1, 4):
                f.put(lx, hoop + (-k if up else k), INK[0], "mark")


# ---- In-betweens --------------------------------------------------------

def _lerp(a, b, t):
    if isinstance(a, tuple):
        return tuple(_lerp(x, y, t) for x, y in zip(a, b))
    return a + (b - a) * t


def _turn(a, b, t):
    """A way [t] of the way round from [a] to [b], the short way, as a unit
    vector: a tool swings through its arc rather than shrinking across it."""
    if a is None or b is None:
        return b if t >= 0.5 else a
    u, v = math.atan2(a[1], a[0]), math.atan2(b[1], b[0])
    d = (v - u + math.pi) % (2 * math.pi) - math.pi
    w = u + d * t
    return (round(math.cos(w), 3), round(math.sin(w), 3))


def tween(a: Pose, b: Pose, t: float = 0.5, **over) -> Pose:
    """An in-between [t] of the way from [a] to [b]: everything that moves
    eased between them, what can't be (its face, its extras and props, which
    arm's in front) the nearer one's. [over] sets any of it outright: a
    breakdown favors an arc, drags its antennae or changes its face early."""
    near = b if t >= 0.5 else a
    fields = {k: getattr(near, k) for k in Pose.__dataclass_fields__}
    for k in ("near", "far", "feet", "reach", "kneel", "lean", "squash", "look"):
        fields[k] = _lerp(getattr(a, k), getattr(b, k), t)
    for k in ("bob", "antennae", "head_dx", "hat", "nod"):
        fields[k] = _whole(_lerp(getattr(a, k), getattr(b, k), t))
    for k in ("tool", "drill"):
        fields[k] = _turn(getattr(a, k), getattr(b, k), t)
    if a.stowed is not None and b.stowed is not None:
        fields["stowed"] = _lerp(a.stowed, b.stowed, t)
    if a.prop_at is not None and b.prop_at is not None:
        fields["prop_at"] = _lerp(a.prop_at, b.prop_at, t)
    fields["smear"] = None
    fields.update(over)
    return Pose(**fields)


def smear(f: Figure, hand, came, way) -> None:
    """The blur of a mallet swung round [hand] from pointing [came] to
    [way]: an arc of its gold thinning out behind it, streaked so it reads
    as speed."""
    u, v = math.atan2(came[1], came[0]), math.atan2(way[1], way[0])
    if v < u:
        v += 2 * math.pi
    seen = set()
    for i in range(140):
        k = i / 139
        a = u + (v - u) * k
        wide = 1 + 6 * k
        for j in range(int(wide * 2) + 1):
            r = 13.5 - j / 2
            q = (int(hand[0] + math.cos(a) * r), int(hand[1] + math.sin(a) * r))
            if q in seen or ((j // 2) % 2 and k < 0.75):
                continue
            seen.add(q)
            f.put(*q, GOLD[3] if j < 3 else GOLD[2] if k > 0.5 else "cream2", "hammer")


# ---- Randy: short and round, facing right; his feet on row 64 ---------------

RANDY_HIP = 50.0
RANDY_SHOULDERS = ((9.0, 37.0), (25.0, 37.0))
HIP = ((5, 41), (8.5, 45.5))
RANDY = {
    # A hand on his hip, the mallet up beside him.
    "rest": Pose(near=((29, 41), (31, 43)), far=HIP, tool=(0.2, -1)),
    "blink": Pose(near=((29, 41), (31, 43)), far=HIP, tool=(0.2, -1), face="blink"),
    # A strut, his hand on his hip, the other swinging, his mallet hung
    # from his belt.
    "walk1": Pose(near=((30, 42), (33, 46)), far=HIP, stowed=-0.15, feet=((2, 0), (-2, 0)), antennae=1, face="happy"),
    "walk2": Pose(near=((29, 42), (30, 47)), far=HIP, stowed=0, feet=((0, 1), (0, 0)), bob=-1, face="happy"),
    "walk3": Pose(near=((28, 42), (27, 47)), far=HIP, stowed=0.15, feet=((-2, 0), (2, 0)), antennae=-1, face="happy"),
    "walk4": Pose(near=((29, 42), (30, 47)), far=HIP, stowed=0, feet=((0, 0), (0, 1)), bob=-1, face="happy"),
    # Hammering: the mallet up behind his head, cocked back as he leans
    # into it, down on the thing with a "hup!", and bouncing off it.
    "raise": Pose(near=((32, 33), (32, 27)), far=HIP, tool=(0.3, -1), behind=True, face="grit"),
    "windup": Pose(
        near=((33, 29), (34, 22)), far=HIP, tool=(-0.15, -1), behind=True, face="grit", head_dx=-1, antennae=-1
    ),
    "strike": Pose(near=((31, 42), (36, 45)), far=HIP, tool=(1, 0.55), bob=1, face="hup", head_dx=1, antennae=2),
    "recoil": Pose(near=((31, 40), (35, 39)), far=HIP, tool=(0.9, -0.45), antennae=1),
    # Whacked his thumb: hopping, shaking it, then blowing on it.
    "ouch": Pose(
        near=((28, 45), (30, 50)),
        far=((2, 38), (0, 31)),
        tool=(0.2, 1),
        feet=((0, 0), (0, 3)),
        face="ouch",
        antennae=-2,
        extras=(("star", -5, 25), ("star", 2, 21)),
    ),
    "ouch2": Pose(
        near=((28, 45), (30, 50)),
        far=((3, 37), (1, 29)),
        tool=(0.2, 1),
        feet=((0, 3), (0, 0)),
        bob=-2,
        face="ouch",
        antennae=2,
        extras=(("star", -4, 22), ("star", -6, 30)),
    ),
    "blow": Pose(
        near=((28, 45), (30, 50)),
        far=((14, 41), (22, 33)),
        tool=(0.2, 1),
        over=True,
        face="blow",
        extras=(("puff", 24, 27),),
    ),
    # A wink and a thumbs up, the mallet over his shoulder.
    "thumbsup": Pose(
        near=((28, 37), (27, 32)),
        far=((19, 43), (30, 39)),
        tool=(-0.45, -1),
        behind=True,
        over=True,
        thumb=True,
        face="wink",
        extras=(("star", 32, 25),),
    ),
    # Whistling, leaning on his mallet, tapping a foot.
    "whistle": Pose(
        near=((30, 45), (32, 46)), far=HIP, tool=(0.2, 1), face="whistle", antennae=1, extras=(("note", 33, 14),)
    ),
    "whistle2": Pose(
        near=((30, 45), (32, 46)),
        far=HIP,
        tool=(0.2, 1),
        feet=((0, 0), (0, 2)),
        face="whistle",
        antennae=-1,
        extras=(("note", 36, 9),),
    ),
    # Built: the mallet held high, beaming.
    "happy": Pose(near=((30, 32), (30, 26)), far=HIP, tool=(0.15, -1), face="content"),
    # ---- The build's story (docs/ant-build-story-plan.md) ----
    # Skidding to a stop, leaning back, arms out; then hands on his hips.
    "hips": Pose(near=((32, 41), (28, 45)), far=HIP),
    # Moving a thing with Chip, like a couch: both hands out in front
    # under its end, gritting his teeth, shuffling (`lug1` to `lug4`),
    # then crouched setting it down (`lugdown`).
    "lug1": Pose(near=((30, 41), (35, 41)), far=((13, 41), (31, 42)), feet=((2, 0), (-2, 0)), face="grit", antennae=1),
    "lug2": Pose(near=((30, 41), (35, 41)), far=((13, 41), (31, 42)), feet=((0, 1), (0, 0)), bob=1, face="grit"),
    "lug3": Pose(near=((30, 41), (35, 41)), far=((13, 41), (31, 42)), feet=((-2, 0), (2, 0)), face="grit", antennae=-1),
    "lug4": Pose(near=((30, 41), (35, 41)), far=((13, 41), (31, 42)), feet=((0, 0), (0, 1)), bob=1, face="grit"),
    "lugdown": Pose(near=((31, 45), (35, 47)), far=((14, 45), (31, 48)), bob=4, feet=((-2, 0), (3, 0)), head_dx=1, face="hup"),
}


# ---- Randy's acting: his build stories' key poses, then the breakdowns
# between them. Each action is staged the same way: it gathers itself the
# other way first (anticipation), goes through its arc, lands past where it
# stops (squashed, his hat and antennae still coming) and settles.

UPHIP = ((32, 41), (28, 45))
RANDY.update({
    # The big swing. Sizing it up, one eye shut, the mallet's head laid on
    # the mark; sinking as he gathers it up; right back on his heels, all of
    # him stretched behind it; then round and down on it.
    "aim": Pose(near=((31, 41), (35, 43)), far=HIP, tool=(1, 0.5), lean=2, nod=1, look=(1, 1), face="aim"),
    "gather": Pose(near=((29, 45), (30, 49)), far=((6, 43), (11, 48)), tool=(0.75, 0.65), bob=3, squash=1.5, lean=1, look=(1, 1), face="set", antennae=1),
    "heft": Pose(near=((33, 36), (35, 30)), far=((6, 42), (12, 45)), tool=(0.75, -0.7), behind=True, bob=0, lean=-1, look=(1, 0), face="set", antennae=2),
    "cocked": Pose(near=((36, 29), (38, 22)), far=((8, 41), (17, 43)), tool=(0.1, -1), behind=True, bob=-1, squash=-1.5, lean=-4, look=(2, 1), face="strain", antennae=-1, feet=((0, 0), (1, 2))),
    "cocked2": Pose(near=((36, 28), (38, 20)), far=((8, 41), (18, 42)), tool=(-0.25, -1), behind=True, bob=-1, squash=-2, lean=-5, look=(2, 1), face="strain", antennae=-3, feet=((0, 0), (1, 3))),
    "wham1": Pose(near=((33, 33), (38, 35)), far=((5, 41), (4, 46)), tool=(0.95, -0.2), bob=0, squash=-1, lean=3, look=(2, 1), face="strain", antennae=-4, smear=(-0.1, -1), feet=((-1, 0), (1, 0))),
    "wham": Pose(near=((31, 43), (36, 47)), far=((4, 41), (1, 46)), tool=(1, 0.4), bob=3, squash=2, hat=3, lean=5, look=(1, 1), face="hup", antennae=-2, feet=((-2, 0), (1, 0))),
    "wham2": Pose(near=((31, 43), (36, 46)), far=((4, 41), (3, 46)), tool=(1, 0.3), bob=2, squash=1, hat=0, lean=4, look=(1, 1), face="hup", antennae=3, feet=((-2, 0), (1, 0))),
    "bounce": Pose(near=((32, 38), (36, 37)), far=((4, 41), (6, 46)), tool=(0.85, -0.5), bob=0, lean=1, look=(1, 1), face="intent", antennae=-1),
    # Little taps, quick and light, from the wrist.
    "tapup": Pose(near=((31, 40), (35, 40)), far=HIP, tool=(0.8, -0.6), lean=2, look=(1, 1), face="intent"),
    "tapdown": Pose(near=((31, 42), (36, 44)), far=HIP, tool=(1, 0.4), lean=3, nod=1, look=(1, 1), face="intent", antennae=1),
    # A twirl of the mallet round his fingers, pleased with himself.
    "twirl1": Pose(near=((31, 40), (34, 38)), far=HIP, tool=(0.7, -0.7), lean=-1, face="smirk"),
    "twirl2": Pose(near=((31, 40), (34, 37)), far=HIP, tool=(0.8, 0.6), lean=-1, face="smirk", smear=(0.7, -0.7)),
    "twirl3": Pose(near=((31, 40), (34, 38)), far=HIP, tool=(-0.7, 0.7), lean=-1, face="smirk", smear=(0.8, 0.6), antennae=1),
    "twirl4": Pose(near=((31, 40), (34, 38)), far=HIP, tool=(-0.6, -0.8), lean=-1, face="smirk", smear=(-0.7, 0.7)),
    # Looking the spot over under his hand; then a point, wound up for.
    "shade": Pose(near=((33, 34), (30, 24)), far=HIP, lean=3, head_dx=1, look=(2, 0), face="glance", antennae=1),
    "shade2": Pose(near=((33, 34), (29, 24)), far=HIP, lean=1, head_dx=-1, look=(-1, 0), face="glanceback", antennae=-1),
    "pointback": Pose(near=((29, 42), (22, 40)), far=HIP, bob=1, squash=1, lean=-2, look=(1, 0), face="set"),
    "pointout": Pose(near=((33, 37), (41, 35)), far=HIP, prop="finger", lean=4, squash=-1, look=(2, 1), face="set", antennae=-2),
    "pointhold": Pose(near=((33, 37), (39, 36)), far=HIP, prop="finger", lean=3, look=(2, 1), face="set", antennae=1),
    # Hands on hips, rocking on his heels; a curt nod.
    "sure": Pose(near=UPHIP, far=HIP, lean=-1, squash=-0.5, face="proud", feet=((0, 0), (0, 1))),
    "nodup": Pose(near=UPHIP, far=HIP, lean=-1, nod=-1, look=(1, -1), face="rest"),
    "noddown": Pose(near=UPHIP, far=HIP, lean=1, nod=2, look=(1, 1), face="blink", antennae=2),
    # Down with the tape's end, eyes on it, then watching Chip go.
    "sink": Pose(near=((31, 45), (32, 51)), far=HIP, prop="tab", bob=3, squash=1, lean=2, look=(1, 1), face="intent", feet=((-1, 0), (2, 0))),
    "watch": Pose(near=((31, 48), (33, 53)), far=HIP, prop="tab", bob=6, feet=((-2, 0), (3, 0)), lean=1, look=(2, -1), face="glance", antennae=1),
    "scribe1": Pose(near=((31, 48), (33, 53)), far=HIP, prop="pencil", bob=6, feet=((-2, 0), (3, 0)), lean=3, look=(1, 1), face="intent"),
    "scribe2": Pose(near=((31, 48), (36, 52)), far=HIP, prop="pencil", bob=6, feet=((-2, 0), (3, 0)), lean=3, look=(2, 1), face="intent", antennae=1),
    # The mallet on his thumb: it lands, nothing for a beat, then it does.
    "numb": Pose(near=((31, 43), (36, 46)), far=((14, 44), (28, 47)), tool=(1, 0.35), over=True, bob=2, lean=3, face="jolt", hat=1, antennae=0),
    "swell": Pose(near=((29, 45), (30, 50)), far=((12, 41), (22, 38)), tool=(0.2, 1), over=True, thumb=True, bob=1, squash=1.5, lean=-1, look=(1, 1), face="strain", antennae=-2),
    "yow": Pose(near=((28, 45), (30, 50)), far=((3, 34), (4, 24)), tool=(0.2, 1), bob=-1, squash=-1.5, lean=-3, hat=2, feet=((0, 4), (0, 5)), face="ouch", antennae=-3, extras=(("star", -3, 18), ("star", 8, 14), ("star", -6, 28))),
    "yow2": Pose(near=((28, 45), (31, 50)), far=((2, 37), (0, 29)), tool=(0.2, 1), bob=1, squash=1, lean=2, feet=((0, 3), (0, 0)), face="ouch", antennae=3, extras=(("star", -5, 22), ("star", 2, 17))),
    "blowing": Pose(near=((28, 45), (30, 50)), far=((14, 42), (23, 34)), tool=(0.2, 1), over=True, thumb=True, lean=1, nod=1, look=(1, 1), face="blow", extras=(("puff", 26, 25),)),
    # Oho, and caught at it: a real grin, then a cough and back to gruff.
    "startled": Pose(near=((31, 36), (36, 31)), far=((3, 37), (-1, 32)), bob=-2, squash=-2, hat=3, lean=-4, face="jolt", antennae=-3, feet=((0, 2), (0, 3))),
    "delight": Pose(near=((32, 34), (35, 26)), far=((2, 35), (-1, 27)), bob=-2, squash=-1, hat=1, lean=-1, face="beam", antennae=2, feet=((0, 1), (0, 2))),
    "delight2": Pose(near=((32, 36), (36, 30)), far=((2, 37), (-2, 31)), bob=1, squash=1.5, lean=0, face="beam", antennae=-2),
    "ahem": Pose(near=((30, 40), (25, 34)), far=HIP, lean=-1, squash=0.5, look=(1, 0), face="glance"),
    "stroke1": Pose(near=((30, 39), (26, 33)), far=HIP, lean=-2, look=(1, 0), face="proud"),
    "stroke2": Pose(near=((31, 39), (30, 34)), far=HIP, lean=-2, look=(1, 0), face="proud", antennae=1),
    # Wiping his brow: along under the brim, and flicking it off.
    "wipe1": Pose(near=((33, 34), (28, 23)), far=HIP, lean=-1, squash=0.5, face="relief"),
    "wipe2": Pose(near=((31, 32), (17, 22)), far=HIP, lean=-2, squash=0.5, nod=1, face="relief", antennae=-1),
    "wipe3": Pose(near=((33, 40), (39, 44)), far=HIP, lean=1, face="relief", antennae=2, extras=(("sweat", 40, 47),)),
    # Heave: leaning in to it, then right back with all of him.
    "heave1": Pose(near=((32, 44), (38, 45)), far=((24, 46), (36, 47)), feet=((-3, 0), (2, 0)), lean=4, bob=2, squash=1.5, look=(1, 1), face="set", antennae=1),
    "heave2": Pose(near=((31, 43), (33, 44)), far=((22, 45), (31, 46)), feet=((-4, 0), (2, 1)), lean=-6, bob=1, squash=-1, look=(1, 0), face="strain", antennae=-3),
    # Whistling as he works: his whole round self swaying to it.
    "sway1": Pose(near=((30, 44), (33, 46)), far=HIP, tool=(0.2, 1), lean=-2, face="whistle", antennae=2, feet=((0, 0), (0, 2)), extras=(("note", 33, 14),)),
    "sway2": Pose(near=((30, 45), (33, 47)), far=HIP, tool=(0.2, 1), lean=2, bob=1, squash=1, face="whistle", antennae=-2, extras=(("note", 32, 8),)),
    # A yawn that takes him over, and shaking it off.
    "yawn1": Pose(near=((30, 40), (26, 36)), far=((4, 38), (2, 32)), lean=-2, squash=-1, face="ahhsleep", antennae=-1),
    "yawn2": Pose(near=((30, 38), (28, 33)), far=((2, 33), (1, 23)), lean=-4, bob=-1, squash=-2.5, look=(0, -1), face="yawn", antennae=-3),
    "drowse": Pose(near=((31, 44), (31, 49)), far=((5, 43), (6, 49)), lean=2, bob=2, squash=1.5, nod=2, look=(1, 1), face="sleepy", antennae=2, extras=(("zed", 34, 12),)),
    # A hand out to steady his hat as Chip sneezes it off him.
    "clutch": Pose(near=((33, 30), (30, 16)), far=((3, 41), (0, 45)), lean=-4, bob=1, squash=1, face="wince", antennae=-4),
    "sideeye": Pose(near=((31, 41), (28, 45)), far=HIP, lean=-1, look=(2, 0), face="glance"),
    # Pressing it to see; it throws him.
    "lay": Pose(near=((32, 43), (37, 46)), far=((22, 44), (34, 47)), lean=4, bob=1, look=(1, 1), face="intent"),
    "bear": Pose(near=((32, 47), (37, 51)), far=((24, 48), (34, 52)), lean=5, bob=3, squash=2, look=(1, 1), face="set", antennae=2),
    # Patting stones or earth down with the flat of his hands.
    "pat1": Pose(near=((32, 46), (35, 47)), far=((20, 48), (31, 53)), bob=6, lean=4, feet=((-2, 0), (3, 0)), look=(1, 1), face="intent"),
    "pat2": Pose(near=((32, 49), (36, 54)), far=((20, 45), (31, 47)), bob=6, lean=4, feet=((-2, 0), (3, 0)), look=(1, 1), face="intent", antennae=1),
})


def between(poses: dict, new: str, a: str, b: str, t: float = 0.5, **over) -> None:
    poses[new] = tween(poses[a], poses[b], t, **over)


between(RANDY, "rest>gather", "rest", "gather", 0.55, antennae=-1)
between(RANDY, "aim>gather", "aim", "gather")
between(RANDY, "gather>heft", "gather", "heft", 0.45, tool=(1, 0.05), antennae=2)
between(RANDY, "heft>cocked", "heft", "cocked", 0.55, tool=(0.1, -1), antennae=2)
between(RANDY, "bounce>rest", "bounce", "rest", 0.5, squash=0.5)
between(RANDY, "rest>aim", "rest", "aim", 0.5, nod=1)
between(RANDY, "hips>shade", "hips", "shade", 0.5, face="blink")
between(RANDY, "shade>shade2", "shade", "shade2", 0.5, nod=1, face="blink")
between(RANDY, "hips>pointback", "hips", "pointback", 0.5)
between(RANDY, "pointhold>sure", "pointhold", "sure", 0.5, near=((33, 43), (35, 46)), prop=None, face="blink")
between(RANDY, "sure>sink", "sure", "sink", 0.5, face="blink", nod=1)
between(RANDY, "sink>watch", "sink", "watch", 0.6)
between(RANDY, "scribe>sure", "scribe2", "sure", 0.5, prop=None, nod=1, antennae=-2)
between(RANDY, "rest>sure", "rest", "sure", 0.5, tool=(0.3, 0.9), near=((32, 43), (31, 47)))
between(RANDY, "startled>delight", "startled", "delight", 0.5, face="awe")
between(RANDY, "delight>sure", "delight2", "sure", 0.5, near=((33, 40), (34, 42)), far=((3, 41), (4, 43)))
between(RANDY, "ahem>stroke", "ahem", "stroke1", 0.5, face="blink")
between(RANDY, "sure>heave", "sure", "heave1", 0.5, nod=1)
between(RANDY, "heave12", "heave1", "heave2", 0.45, face="strain", antennae=3)
between(RANDY, "heave21", "heave2", "heave1", 0.5, face="strain", antennae=-2)
between(RANDY, "sway12", "sway1", "sway2", 0.5, bob=-1, antennae=2, extras=(("note", 34, 11),))
between(RANDY, "sway21", "sway2", "sway1", 0.5, bob=-1, antennae=-2, extras=(("note", 31, 5),))
between(RANDY, "lay>bear", "lay", "bear", 0.5)
between(RANDY, "sure>lay", "sure", "lay", 0.5, near=((33, 42), (34, 43)))
between(RANDY, "yow>yow2", "yow", "yow2", 0.5, antennae=0, hat=1)
between(RANDY, "yow2>blowing", "yow2", "blowing", 0.5, extras=())
between(RANDY, "blowing>rest", "blowing", "rest", 0.5, near=((31, 43), (33, 46)), tool=(1, 0.1), face="glance", over=False)
between(RANDY, "wipe>rest", "wipe3", "rest", 0.5, tool=(0.8, -0.4), extras=())
between(RANDY, "rest>wipe", "rest", "wipe1", 0.45, tool=None, nod=1)
between(RANDY, "wipe12", "wipe1", "wipe2", 0.5)
between(RANDY, "yawn12", "yawn1", "yawn2", 0.5, face="ahhsleep")
between(RANDY, "yawn2>drowse", "yawn2", "drowse", 0.55, extras=())
between(RANDY, "sure>yawn", "sure", "yawn1", 0.5, face="sleepy")
between(RANDY, "clutch>sideeye", "clutch", "sideeye", 0.5, near=((34, 38), (35, 40)), face="blink")
between(RANDY, "sideeye>rest", "sideeye", "rest", 0.5, tool=(0.8, 0.4), face="blink")
between(RANDY, "sure>pat", "sure", "pat1", 0.5, nod=1)

# ---- Randy running the job: his mallet comes off his belt and goes back,
# and he brings Chip and what he's carrying in: this way, this way, there.
RANDY.update({
    "belt": Pose(near=((31, 44), (25, 47)), far=HIP, stowed=0, nod=1, look=(0, 1), face="intent"),
    "beckon1": Pose(near=((33, 38), (39, 34)), far=HIP, lean=1, look=(2, 0), face="rest", antennae=1),
    "beckon2": Pose(near=((32, 36), (30, 29)), far=HIP, lean=-2, look=(2, 0), face="rest", antennae=-1),
    "halt": Pose(near=((33, 37), (40, 33)), far=HIP, prop="up", lean=-2, squash=0.5, look=(2, 0), face="set", antennae=-2),
    # Squinting along his thumb, to see it's true.
    "sight": Pose(near=((33, 36), (40, 32)), far=HIP, prop="thumb", lean=2, nod=1, look=(1, 0), face="aim"),
    "sight2": Pose(near=((33, 35), (40, 31)), far=HIP, prop="thumb", lean=-2, nod=0, look=(1, 0), face="aim", antennae=1),
    # A hand flat on it, his weight behind it, while Chip works on it.
    "press": Pose(near=((32, 45), (37, 49)), far=((23, 46), (34, 50)), lean=4, bob=2, squash=1, look=(1, 0), face="glance"),
    "press2": Pose(near=((32, 46), (37, 50)), far=((23, 47), (34, 51)), lean=5, bob=2, squash=1.5, look=(1, 1), face="intent", antennae=1),
})
between(RANDY, "beckon12", "beckon1", "beckon2", 0.5)
between(RANDY, "sure>beckon", "sure", "beckon1", 0.5)
between(RANDY, "halt>sure", "halt", "sure", 0.5, prop=None, face="blink")
between(RANDY, "sure>press", "sure", "press", 0.5)

# His walk's passing steps, between its four.
for i in range(1, 5):
    between(RANDY, f"walk{i}b", f"walk{i}", f"walk{i % 4 + 1}", 0.5, squash=0.5 if i % 2 == 0 else -0.5)


def draw_randy(f: Figure, frame: str) -> None:
    pose = RANDY[frame]
    b = pose.bob
    q = pose.squash
    (bf, bu), (ff, fu) = pose.feet
    f.lean_by(pose.lean, RANDY_HIP + b, RANDY_SHOULDERS[0][1] + b)
    # The gaster, peeking out behind.
    f.blob(5.5, 47 + b, 5.0, 5.5, MAROON, "gaster")
    # Boots and rolled cuffs, the back one first.
    for dx, up, x in ((bf, bu, 12.5), (ff, fu, 22.0)):
        boot(f, x + dx, 61 - up)
        f.capsule([(x - 2 + dx, 57.5 - up), (x + 2.5 + dx, 57.5 - up)], 1.3, CUFF, "pants")
    # Round baggy trousers, split between the legs.
    f.blob(17.5, 50.5 + b + q * 0.4, 11.5 + q * 0.6, 6.2 - q * 0.4, SAGE, "pants", p=2.3)
    for y in range(53 + b, 57):
        f.put(17, y, OUTLINE, "outline")
    # The shirt, the bib and its straps, a patch on it.
    f.blob(17.5, 40 + b + q * 0.3, 9.5 + q * 0.5, 6.5 - q * 0.3, SAGE, "thorax", p=2.6)
    for x in range(12, 24):
        f.put(x, 35 + b, "sage0", "thorax")
    for y in range(35 + b, 45 + b):
        f.put(12, y, "sage0", "thorax")
        f.put(23, y, "sage0", "thorax")
    for x, y, c in ((16, 38, "cream1"), (17, 38, "cream1"), (16, 39, "cream0"), (17, 39, "cream0")):
        f.put(x, y + b, c, "thorax")
    for x0 in (12, 22):
        for dx in range(2):
            for dy in range(2):
                f.put(x0 + dx, 35 + b + dy, GOLD[2] if dy == 0 else GOLD[1], "mark")
    # The belt and its buckle, then the pouches (pencils in the front one).
    for x in range(5, 31):
        if f.get(x, 45 + b) in ("thorax", "pants") or f.get(x, 46 + b) in ("thorax", "pants"):
            f.put(x, 45 + b, GOLD[1], "thorax")
            f.put(x, 46 + b, GOLD[0], "thorax")
    f.blob(17.5, 46 + b, 2.2, 1.6, GOLD, "mark", p=4)
    f.put(17, 46 + b, "bark8", "mark")
    if pose.stowed is not None:
        mallet(f, (21.5, 47 + b), (pose.stowed, 1))
    for x, y in ((24, 42), (26, 43)):
        f.capsule([(x + 0.5, y + b + 0.5), (x + 0.5, y + b + 3.5)], 0.6, ["bark12", "cream2"], "hammer")
    f.blob(25.5, 49 + b, 3.0, 2.8, GOLD, "hammer", p=3)
    f.capsule([(23, 47.5 + b), (28, 47.5 + b)], 0.5, ["bark8", "bark8"], "hammer", outline=False)
    f.blob(9.5, 49 + b, 2.6, 2.6, GOLD, "hammer", p=3)
    # The far arm, its hand on his hip (or up over his body).
    def far_arm() -> None:
        sx, sy = RANDY_SHOULDERS[0]
        hand = (pose.far[1][0], pose.far[1][1] + b)
        arm(f, (sx, sy + b), (pose.far[0][0], pose.far[0][1] + b), hand)
        if pose.thumb:
            f.capsule([(hand[0] - 0.3, hand[1] - 1.5), (hand[0] - 0.3, hand[1] - 4.5)], 0.8, MAROON, "leg")

    if not pose.over:
        far_arm()

    def near_arm() -> None:
        hx, hy = pose.near[1]
        if pose.tool is not None:
            if pose.smear is not None:
                smear(f, (hx, hy + b), pose.smear, pose.tool)
            mallet(f, (hx, hy + b), pose.tool)
        sx, sy = RANDY_SHOULDERS[1]
        arm(f, (sx, sy + b), (pose.near[0][0], pose.near[0][1] + b), (hx, hy + b))
        if pose.prop:
            prop(f, pose.prop, (hx, hy + b), pose.prop_at)
            f.blob(hx, hy + b, 1.8, 1.8, MAROON, "leg")

    if pose.behind:
        near_arm()
    # The head: a maroon hood round a cream face, then the hat and antennae.
    d = pose.head_dx
    n, h = pose.nod + max(0, _whole(q * 0.7)), pose.hat - _whole(q * 0.7)
    lx, ly = _whole(pose.look[0]), _whole(pose.look[1])
    head = (17.0 + d, 23.5 + b + n, 13.5 + q * 0.7, 11.0 - q * 0.7)
    f.blob(*head, MAROON, "head", p=2.1)

    def in_head(x, y):
        u, v = (x + 0.5 - head[0]) / head[2], (y + 0.5 - head[1]) / head[3]
        return abs(u) ** 2.1 + abs(v) ** 2.1 <= 1

    f.blob(18.0 + d + lx * 0.5, 26.5 + b + n, 10.8 + q * 0.5, 8.6 - q * 0.4, CREAM, "head", keep=in_head, outline=False, soft=0.6)
    face(f, RANDY_FACE, 8 + d + lx, 18 + b + n + ly, pose.face)
    hat(f, 17 + d, 15 + b + n - h, 12, 9, (4 + d, 31 + d))
    antennae(f, ((12 + d, 8), (22 + d, 8)), b + n - h, pose.antennae)
    if pose.over:
        far_arm()
    if not pose.behind:
        near_arm()
    extras(f, pose)


# ---- Chip: tall and lanky, facing right; his feet on row 86 ----------------

CHIP_HIP = 57.0
CHIP_SHOULDERS = ((7.5, 41.0), (19.5, 41.0))
HANG = ((5, 48), (5.5, 54))
HOLD = ((23, 47), (21, 51))
# His far hand steadying the work while he saws; the saw's way down, as
# carried, and in the cut.
STEADY = ((12, 50), (17, 58))
DOWN = (0.3, 1)
SAW = (1, 0.5)
DRILL_WAY = (1, 0.12)
CHIP = {
    # The saw hanging from his hand, teeth forward.
    "rest": Pose(near=HOLD, far=HANG, far_front=False, tool=DOWN),
    "blink": Pose(near=HOLD, far=HANG, face="blink", far_front=False, tool=DOWN),
    # A lanky lope: his long arms swinging, a big bob, antennae bouncing,
    # his saw slung on his back.
    "walk1": Pose(near=((20, 48), (17, 53)), far=((5, 48), (8.5, 54)), feet=((3, 0), (-3, 0)), far_front=False, antennae=1, stowed=-0.15, face="happy"),
    "walk2": Pose(near=((21, 48), (21, 54)), far=HANG, feet=((0, 2), (0, 0)), bob=-2, far_front=False, antennae=-1, stowed=0, face="happy"),
    "walk3": Pose(near=((22, 48), (25, 53)), far=((4, 48), (2.5, 54)), feet=((-3, 0), (3, 0)), far_front=False, antennae=-1, stowed=0.15, face="happy"),
    "walk4": Pose(near=((21, 48), (21, 54)), far=HANG, feet=((0, 0), (0, 2)), bob=-2, far_front=False, antennae=1, stowed=0, face="happy"),
    # Sawing: his tongue out, the saw drawn back, then pushed through the
    # cut with his whole lanky body behind it, sawdust spilling.
    "sawback": Pose(near=((17, 50), (21, 56)), far=STEADY, tool=SAW, reach=20, head_dx=-1, face="focus"),
    "sawpush": Pose(
        near=((25, 50), (31, 57)),
        far=STEADY,
        tool=SAW,
        reach=20,
        bob=1,
        head_dx=2,
        face="focus",
        antennae=1,
        extras=(("dust", 42, 68),),
    ),
    # Drilling, his saw slung on his back: the drill held level at the
    # work, his far hand on its back, tongue out, the bit turning and wood
    # curls flying, leaning in to push it through; pulling it back out.
    "drill1": Pose(near=((23, 50), (27, 56)), far=((14, 49), (24, 51)), drill=DRILL_WAY, stowed=0, head_dx=1, face="focus"),
    "drill2": Pose(
        near=((23, 50), (27, 56)), far=((14, 49), (24, 51)), drill=DRILL_WAY, spin=1, stowed=0, head_dx=1, face="focus",
        antennae=1, extras=(("curls", 41, 47),),
    ),
    "drillpush": Pose(
        near=((25, 50), (30, 56)), far=((15, 49), (27, 51)), drill=DRILL_WAY, stowed=0, bob=1, head_dx=2, face="focus",
        antennae=-1, extras=(("curls2", 43, 46),),
    ),
    "drillblink": Pose(near=((21, 50), (24, 55)), far=((13, 49), (21, 50)), drill=DRILL_WAY, spin=None, stowed=0, face="blink"),
    "drillback": Pose(near=((21, 50), (24, 55)), far=((13, 49), (21, 50)), drill=DRILL_WAY, spin=None, stowed=0, face="happy"),
    # It stalls: he lifts it to peer down its bit, puzzled; it whirrs back
    # to life in his face.
    "drillpeek": Pose(
        near=((24, 48), (24, 42)), far=HANG, far_front=False, drill=(0.6, -1), spin=None, stowed=0, head_dx=-1,
        face="puzzled", extras=(("question", 2, 9),),
    ),
    "drillwhirr": Pose(
        near=((24, 48), (25, 42)), far=HANG, far_front=False, drill=(0.6, -1), spin=1, stowed=0, bob=-1, head_dx=-3,
        face="surprised", antennae=3, extras=(("whirr", 30, 24), ("curls", 31, 30)),
    ),
    # Puzzled: a hand up scratching his head.
    "scratch": Pose(near=HOLD, far=((0, 36), (3.5, 30)), face="puzzled", tool=DOWN, extras=(("question", 27, 9),)),
    "scratch2": Pose(
        near=HOLD, far=((0, 35), (5, 28.5)), face="puzzled", antennae=1, tool=DOWN, extras=(("question", 28, 8),)
    ),
    # The saw sticks in the cut: he tugs, leaning back, then it pops free,
    # flies up and twangs, its blade wobbling, while he stares at it.
    "stuck": Pose(
        near=((25, 51), (31, 57)), far=STEADY, tool=SAW, reach=20, head_dx=-2, face="bonk", antennae=-2
    ),
    "tug": Pose(
        near=((23, 52), (30, 57)),
        far=((14, 52), (27, 57)),
        tool=SAW,
        reach=20,
        bob=1,
        head_dx=-3,
        feet=((-2, 0), (2, 1)),
        face="bonk",
        antennae=-3,
        extras=(("sweat", 25, 19),),
    ),
    "pop": Pose(
        near=((25, 45), (27, 38)),
        far=((3, 46), (0, 40)),
        tool=(0.55, -1),
        reach=20,
        bob=-1,
        head_dx=-2,
        feet=((-3, 0), (-1, 2)),
        face="surprised",
        antennae=3,
        extras=(("bang", 1, 2),),
    ),
    "wobble1": Pose(
        near=((25, 47), (25, 41)), far=HANG, far_front=False, tool=(0.8, -1), reach=20, wobble=1, face="dizzy",
        antennae=2,
    ),
    "wobble2": Pose(
        near=((25, 47), (25, 41)), far=HANG, far_front=False, tool=(0.8, -1), reach=20, wobble=2, face="dizzy",
        antennae=-1,
    ),
    "sheepish": Pose(near=HOLD, far=((0, 36), (3.5, 30)), face="sheepish", tool=DOWN, extras=(("sweat", 26, 19),)),
    # A sneeze coming on (his head going back), and coming.
    "ahh": Pose(near=HOLD, far=HANG, far_front=False, bob=-1, head_dx=-1, face="ahh", antennae=-1, tool=DOWN),
    "ahh2": Pose(near=HOLD, far=HANG, far_front=False, bob=-2, head_dx=-2, face="ahh2", antennae=-2, tool=DOWN),
    "choo": Pose(
        near=HOLD,
        far=HANG,
        far_front=False,
        bob=2,
        head_dx=2,
        face="choo",
        antennae=3,
        tool=DOWN,
        extras=(("spray", 26, 29), ("spray", 30, 25)),
    ),
    # Built: the saw held high, both arms up; then a wipe of his brow.
    "happy": Pose(near=((24, 36), (24, 30)), far=((1, 36), (3, 30)), face="happy", tool=(0.25, -1)),
    "phew": Pose(near=HOLD, far=((0, 34), (9, 21)), face="sheepish", tool=DOWN, extras=(("sweat", 26, 18),)),
    # ---- The build's story (docs/ant-build-story-plan.md) ----
    # The blueprint, upside down, puzzling; turned round; a little nod.
    "nod": Pose(near=((21, 49), (22, 54)), far=HANG, far_front=False, bob=1, head_dx=1, face="happy", antennae=1),
    # Walking the tape out, small steps, the case held out; holding it.
    "tape1": Pose(near=((23, 48), (27, 50)), far=HANG, far_front=False, prop="tape", feet=((2, 0), (-2, 0)), antennae=1),
    "tape2": Pose(near=((23, 48), (27, 50)), far=HANG, far_front=False, prop="tape", feet=((0, 1), (0, 0)), bob=-1, antennae=-1),
    "tapehold": Pose(near=((23, 48), (27, 50)), far=HANG, far_front=False, prop="tape"),
    # Down on one knee holding a leg steady; flinching away from the mallet.
    # Moving a thing with Randy: stooped, his long arms down in front
    # under its end, his tongue out (`lug1` to `lug4`), then kneeling to
    # set it down (`lugdown`).
    "lug1": Pose(near=((22, 50), (26, 56)), far=((12, 52), (24, 57)), bob=4, kneel=2, feet=((3, 0), (-3, 0)), head_dx=1, face="focus", antennae=1),
    "lug2": Pose(near=((22, 50), (26, 56)), far=((12, 52), (24, 57)), bob=5, kneel=2, feet=((0, 2), (0, 0)), head_dx=1, face="focus"),
    "lug3": Pose(near=((22, 50), (26, 56)), far=((12, 52), (24, 57)), bob=4, kneel=2, feet=((-3, 0), (3, 0)), head_dx=1, face="focus", antennae=-1),
    "lug4": Pose(near=((22, 50), (26, 56)), far=((12, 52), (24, 57)), bob=5, kneel=2, feet=((0, 0), (0, 2)), head_dx=1, face="focus"),
    "lugdown": Pose(near=((24, 56), (28, 61)), far=((14, 58), (26, 62)), bob=8, knelt=True, head_dx=1, face="happy"),
    # One finger on the leaf, timidly.
    "poke": Pose(near=((24, 55), (28, 62)), far=HANG, far_front=False, prop="finger", bob=8, knelt=True, head_dx=2, face="shy"),
}


# ---- Chip's acting: careful, limber, a beat behind and always watching
# Randy; more of him bends, so he leans further and settles slower.

KNEEL = dict(bob=8, knelt=True)
GRASP = dict(near=((26, 52), (31, 58)), far=((18, 56), (30, 64)))
CHIP.update({
    # Unrolling the plan, reading down it, looking over its top at the
    # spot, and seeing it there.
    "plan1": Pose(near=((22, 49), (25, 46)), far=((9, 49), (13, 46)), prop="blueprint2", prop_at=(19, 45), lean=1, nod=2, look=(1, 1), face="intent"),
    "plan2": Pose(near=((22, 50), (25, 48)), far=((9, 50), (13, 48)), prop="blueprint2", prop_at=(19, 47), lean=3, nod=-1, look=(2, 0), face="glance", antennae=1),
    "plan3": Pose(near=((22, 48), (25, 45)), far=((9, 48), (13, 45)), prop="blueprint2", prop_at=(19, 44), lean=-1, bob=-1, squash=-1, face="awe", antennae=-2),
    # A quick eager nod.
    "yes1": Pose(near=((22, 48), (23, 53)), far=HANG, far_front=False, nod=-1, lean=-1, look=(1, -1), face="beam", antennae=-1),
    "yes2": Pose(near=((22, 48), (23, 53)), far=HANG, far_front=False, nod=3, lean=2, look=(1, 1), face="beam", antennae=3),
    # Reading the tape: held close, then the number got.
    "read1": Pose(near=((24, 46), (25, 41)), far=HANG, far_front=False, prop="tape", lean=2, nod=2, look=(1, 1), face="intent"),
    "read2": Pose(near=((24, 46), (26, 41)), far=((6, 40), (9, 34)), prop="tape", lean=-1, bob=-1, squash=-1, face="awe", antennae=-2),
    # The tape snaps home: he's off the ground.
    "snap": Pose(near=((24, 41), (28, 35)), far=((3, 41), (0, 35)), prop="tape", feet=((-1, 3), (1, 4)), bob=-3, squash=-2, hat=3, lean=-3, face="jolt", antennae=-3),
    "snap2": Pose(near=((23, 46), (27, 45)), far=((4, 46), (2, 48)), prop="tape", bob=2, squash=1.5, kneel=2, lean=1, face="nervous", antennae=3),
    # Down on a knee holding it for Randy: eyes on the leg; shrinking from
    # the mallet with one eye open; the jolt of it, hat and all; and a look
    # to see it's over.
    "steady": Pose(**KNEEL, **GRASP, lean=2, look=(1, 1), face="intent"),
    "brace": Pose(**KNEEL, **GRASP, lean=-4, squash=1.5, nod=2, look=(-1, 0), face="wince", antennae=-3),
    "jolted": Pose(knelt=True, bob=5, **GRASP, lean=-2, squash=-2, hat=5, look=(0, 0), face="jolt", antennae=3),
    "jolted2": Pose(**KNEEL, **GRASP, lean=-2, squash=1.5, hat=0, look=(0, 1), face="squash", antennae=-3),
    "peek": Pose(**KNEEL, **GRASP, lean=0, nod=0, look=(1, 0), face="peek", antennae=1),
    "eased": Pose(**KNEEL, **GRASP, lean=1, nod=1, look=(1, 0), face="relief"),
    # Sawing from his heels to his fingertips: right back, right through.
    "saw1": Pose(near=((15, 49), (19, 54)), far=STEADY, tool=SAW, reach=20, lean=-3, look=(1, 1), face="intent", antennae=2, feet=((-3, 0), (2, 0))),
    "saw3": Pose(near=((26, 50), (31, 57)), far=STEADY, tool=SAW, reach=14, lean=4, bob=2, squash=1, look=(2, 1), face="set", antennae=-2, feet=((-3, 1), (2, 0)), extras=(("dust", 36, 68),)),
    # Down to blow the dust off his cut, cheeks out.
    "huff1": Pose(near=((22, 50), (24, 55)), far=STEADY, tool=(0.3, 1), lean=-1, nod=-1, squash=-1, face="ahh", antennae=-1),
    "huff2": Pose(near=((22, 50), (24, 55)), far=STEADY, tool=(0.3, 1), lean=6, bob=2, nod=2, look=(2, 1), face="puffed", antennae=2, extras=(("spray", 29, 34), ("puff", 36, 38))),
    # Leaning into the drill, shaken by it.
    "bore1": Pose(near=((24, 50), (28, 56)), far=((14, 49), (25, 51)), drill=DRILL_WAY, stowed=0, lean=2, look=(1, 1), face="set", antennae=2, extras=(("curls", 37, 46),)),
    "bore2": Pose(near=((24, 50), (29, 56)), far=((14, 49), (26, 51)), drill=DRILL_WAY, spin=1, stowed=0, lean=4, bob=1, look=(1, 1), face="set", antennae=-2, extras=(("curls2", 36, 44),)),
    "bored": Pose(near=((23, 46), (25, 41)), far=HANG, far_front=False, drill=(0.5, -1), spin=None, stowed=0, lean=-2, look=(1, 0), face="smirk"),
    # Hands together, delighted; clapping.
    "clap1": Pose(near=((25, 45), (23, 38)), far=((4, 45), (8, 38)), lean=-1, bob=-1, squash=-1, face="awe", antennae=2),
    "clap2": Pose(near=((23, 46), (17, 40)), far=((6, 46), (14, 40)), lean=1, bob=1, squash=1, nod=1, face="beam", antennae=-2),
    # Giggling behind his hand at Randy.
    "titter1": Pose(near=((22, 45), (20, 35)), far=HANG, far_front=False, lean=2, nod=1, squash=1, look=(1, 0), face="giggle", antennae=2),
    "titter2": Pose(near=((22, 44), (20, 34)), far=HANG, far_front=False, lean=1, bob=-1, squash=-0.5, look=(1, 0), face="giggle", antennae=-2),
    # Wiping his brow with his sleeve; a small shy thumbs up.
    "mop1": Pose(near=((21, 48), (22, 54)), far=((0, 35), (4, 22)), lean=-1, face="relief", antennae=-1),
    "mop2": Pose(near=((21, 48), (22, 54)), far=((1, 33), (15, 22)), lean=1, nod=1, face="relief", antennae=1, extras=(("sweat", 26, 18),)),
    "aye": Pose(near=((24, 47), (27, 42)), far=HANG, far_front=False, prop="thumb", lean=-1, squash=-0.5, look=(1, 0), face="smirk"),
    # Humming along, side to side.
    "hum1": Pose(near=((21, 48), (22, 54)), far=HANG, far_front=False, lean=-3, look=(-1, 0), face="hum", antennae=3, feet=((0, 0), (0, 2)), extras=(("note", 27, 8),)),
    "hum2": Pose(near=((21, 48), (22, 54)), far=HANG, far_front=False, lean=3, bob=1, look=(1, 0), face="hum", antennae=-3, feet=((0, 2), (0, 0)), extras=(("note", 30, 4),)),
    # A sneeze: his whole length drawn up and back, and let go.
    "ah1": Pose(near=((22, 46), (21, 40)), far=HANG, far_front=False, lean=-2, nod=-1, squash=-1, look=(0, -1), face="ahh", antennae=-2),
    "ah2": Pose(near=((23, 44), (22, 37)), far=((3, 47), (0, 51)), lean=-6, bob=-2, nod=-2, squash=-2.5, look=(0, -1), face="ahh2", antennae=-4),
    "chooh": Pose(near=((25, 52), (24, 58)), far=((4, 47), (-2, 50)), lean=8, bob=5, nod=3, squash=2.5, hat=3, kneel=3, look=(1, 1), face="choo", antennae=5, feet=((-3, 0), (1, 0)), extras=(("spray", 32, 36), ("spray", 36, 31), ("spray", 35, 40))),
    "sniff": Pose(near=((23, 44), (21, 34)), far=HANG, far_front=False, lean=1, nod=1, look=(1, 1), face="nervous", antennae=-1),
    # Reaching out, all worry, to poor Randy's thumb.
    "ohno": Pose(near=((24, 42), (22, 34)), far=((4, 42), (7, 34)), lean=-3, squash=-1, bob=-1, face="nervous", antennae=-2),
    "gasp": Pose(near=((25, 40), (24, 32)), far=((2, 40), (4, 32)), lean=-4, squash=-2, hat=2, bob=-2, face="jolt", antennae=3, feet=((0, 1), (0, 2))),
    # Hauling: in low, then back with his whole long self.
    "haul1": Pose(near=((25, 52), (31, 57)), far=((15, 54), (29, 58)), bob=5, kneel=5, lean=4, squash=1, look=(1, 1), face="set", feet=((-3, 0), (2, 0))),
    "haul2": Pose(near=((23, 51), (26, 55)), far=((13, 53), (24, 56)), bob=5, kneel=8, lean=-7, squash=-1, look=(1, 0), face="heave", antennae=-3, feet=((-4, 0), (3, 1))),
    # A finger to his lips: shh.
    "shh": Pose(near=((24, 44), (23, 35)), far=((3, 47), (0, 51)), prop="up", lean=3, nod=1, look=(1, 0), face="shush"),
    # Coming up off his knee.
    "carry": Pose(near=((23, 50), (28, 54)), far=((13, 52), (26, 55)), lean=-2, bob=2, kneel=2, face="relief", antennae=1),
})
between(CHIP, "plan12", "plan1", "plan2", 0.5, face="blink")
between(CHIP, "plan23", "plan2", "plan3", 0.5, nod=1, face="blink")
between(CHIP, "plan>yes", "plan3", "yes1", 0.6, prop=None)
between(CHIP, "yes12", "yes1", "yes2", 0.5)
between(CHIP, "read12", "read1", "read2", 0.5, face="blink")
between(CHIP, "snap12", "snap", "snap2", 0.5, hat=4, antennae=0)
between(CHIP, "snap>rest", "snap2", "tapehold", 0.5, face="relief")
between(CHIP, "kneel1", "nod", "steady", 0.45, knelt=False, kneel=5, nod=1, face="intent")
between(CHIP, "steady>brace", "steady", "brace", 0.5)
between(CHIP, "brace>jolted", "jolted", "jolted2", 0.5, face="jolt", hat=4, antennae=0)
between(CHIP, "jolted>peek", "jolted2", "peek", 0.5, face="squash")
between(CHIP, "rise", "steady", "rest", 0.5, knelt=False, kneel=4, tool=None, nod=1, face="blink", antennae=-2)
between(CHIP, "saw2", "saw1", "saw3", 0.5, bob=1, extras=(("dust", 38, 67),))
between(CHIP, "saw4", "saw3", "saw1", 0.5, bob=0, antennae=-2, extras=())
between(CHIP, "saw>huff", "saw4", "huff1", 0.5, face="blink")
between(CHIP, "huff12", "huff1", "huff2", 0.5, face="puffed", extras=())
between(CHIP, "bore>bored", "bore1", "bored", 0.5, spin=None, extras=())
between(CHIP, "clap12", "clap1", "clap2", 0.5)
between(CHIP, "rest>mop", "rest", "mop1", 0.5, face="blink", tool=None)
between(CHIP, "mop12", "mop1", "mop2", 0.5)
between(CHIP, "hum12", "hum1", "hum2", 0.5, bob=-1, antennae=3, feet=((0, 0), (0, 0)), extras=(("note", 29, 6),))
between(CHIP, "hum21", "hum2", "hum1", 0.5, bob=-1, antennae=-3, feet=((0, 0), (0, 0)), extras=(("note", 28, 1),))
between(CHIP, "rest>ah", "rest", "ah1", 0.5, tool=None)
between(CHIP, "ah12", "ah1", "ah2", 0.5)
between(CHIP, "choo>sniff", "chooh", "sniff", 0.5, face="squash", extras=())
between(CHIP, "sniff>rest", "sniff", "rest", 0.5, tool=None)
between(CHIP, "gasp>ohno", "gasp", "ohno", 0.5)
between(CHIP, "haul12", "haul1", "haul2", 0.45, antennae=3)
between(CHIP, "haul21", "haul2", "haul1", 0.5, antennae=-2)
between(CHIP, "rest>haul", "nod", "haul1", 0.5, nod=1)
for i in range(1, 5):
    between(CHIP, f"walk{i}b", f"walk{i}", f"walk{i % 4 + 1}", 0.5)
CHIP["tape3"] = replace(CHIP["tape1"], feet=((-2, 0), (2, 0)), antennae=-1, look=(1, 0))
CHIP["tape4"] = replace(CHIP["tape2"], feet=((0, 0), (0, 1)), antennae=1, look=(1, 0))


# ---- Chip working at the timber: down on a knee to saw and drill what's
# lying there, his tools off his back and slung again, and what he's made
# carried over in both arms.
for name in ("saw1", "saw2", "saw3", "saw4", "huff1", "huff12", "huff2", "stuck", "tug", "bore1", "bore2", "drillback"):
    CHIP["k" + name] = replace(CHIP[name], bob=min(CHIP[name].bob, 1) + 7, knelt=True, kneel=0, feet=((0, 0), (0, 0)))
for name in ("ksaw2", "ksaw3"):
    CHIP[name] = replace(CHIP[name], extras=(("dust", 38, 74),))
CHIP["ktug"] = replace(CHIP["ktug"], extras=(("sweat", 25, 26),))
CHIP["kbore1"] = replace(CHIP["kbore1"], extras=(("curls", 37, 53),))
CHIP["kbore2"] = replace(CHIP["kbore2"], extras=(("curls2", 36, 51),))
CHIP["khuff2"] = replace(CHIP["khuff2"], extras=(("spray", 29, 40), ("puff", 36, 44)))
CHIP.update({
    "sling": Pose(near=((23, 43), (13, 39)), far=HANG, far_front=False, stowed=0, lean=1, nod=1, look=(-1, 0), face="intent", antennae=1),
    "ksling": Pose(near=((23, 43), (13, 39)), far=HANG, far_front=False, stowed=0, **KNEEL, nod=1, look=(-1, 0), face="intent", antennae=1),
    # Up on his feet, arms round it, looking over the top.
    "tote1": Pose(near=((22, 49), (27, 52)), far=((11, 51), (25, 54)), feet=((3, 0), (-3, 0)), lean=-2, face="intent", look=(1, 0), antennae=1),
    "tote2": Pose(near=((22, 49), (27, 52)), far=((11, 51), (25, 54)), feet=((0, 2), (0, 0)), bob=-1, lean=-2, look=(1, 0), antennae=-1),
    "tote3": Pose(near=((22, 49), (27, 52)), far=((11, 51), (25, 54)), feet=((-3, 0), (3, 0)), lean=-2, face="intent", look=(1, 0), antennae=-1),
    "tote4": Pose(near=((22, 49), (27, 52)), far=((11, 51), (25, 54)), feet=((0, 0), (0, 2)), bob=-1, lean=-2, look=(1, 0), antennae=1),
    "tote": Pose(near=((22, 49), (27, 52)), far=((11, 51), (25, 54)), lean=-2, look=(1, 0), face="glance"),
    # Between jobs, his hands empty.
    "idle": Pose(near=((21, 48), (22, 54)), far=HANG, far_front=False),
    "idle2": Pose(near=((21, 48), (22, 54)), far=HANG, far_front=False, lean=1, look=(1, 0), face="glance"),
    # Lowering it onto where it goes, eyes on the edge of it.
    "lower": Pose(near=((24, 51), (30, 57)), far=((14, 53), (28, 59)), bob=3, kneel=3, lean=4, look=(1, 1), face="intent", antennae=1),
})
between(CHIP, "kneel>ksaw", "kneel1", "ksaw1", 0.6, knelt=True, bob=7, face="intent")
between(CHIP, "tote>lower", "tote", "lower", 0.5)
between(CHIP, "steady>tote", "steady", "tote", 0.5, knelt=False, kneel=4, face="heave")

# A tool that's not in hand hasn't gone: Randy's mallet hangs from his belt
# and Chip's saw on his back.
for poses in (RANDY, CHIP):
    for name, pose in poses.items():
        if pose.tool is None and pose.stowed is None:
            poses[name] = replace(pose, stowed=0)


def draw_chip(f: Figure, frame: str) -> None:
    pose = CHIP[frame]
    b = pose.bob
    q = pose.squash
    f.lean_by(pose.lean, CHIP_HIP + b, CHIP_SHOULDERS[0][1] + b)

    def far_arm() -> None:
        sx, sy = CHIP_SHOULDERS[0]
        (ex, ey), (hx, hy) = pose.far
        arm(f, (sx, sy + b), (ex, ey + b), (hx, hy + b))

    # His saw slung on his back, behind everything.
    if pose.stowed is not None:
        saw(f, (10, 40 + b), (-0.85 + pose.stowed, 1), 18)
    # The gaster, peeking out behind.
    f.blob(4.5, 58 + b, 5.0, 6.0, MAROON, "gaster")
    if not pose.far_front:
        far_arm()
    # The legs, the back one first: long, a cargo pocket on it; the front
    # one's knee patched. Then their rolled cuffs and boots.
    for (dx, up), x, back in ((pose.feet[0], 10.0, True), (pose.feet[1], 17.5, False)):
        knee = (x + dx * 0.4 + pose.kneel, 67 - up * 0.5 + b * 0.5 - pose.kneel * 0.4)
        foot = (x + dx, 77.5 - up)
        if pose.knelt and back:
            # The back knee down on the moss, the shin lying back along it
            # to a boot standing on its toe.
            knee, foot = (12.5, 76.5), (3.5, 77.0)
            f.capsule([(x, 56 + b), knee, foot], 2.6, SAGE, "leg", soft=0.6)
            f.capsule([(foot[0] - 0.5, foot[1] - 2.0), (foot[0] - 0.5, foot[1] + 1.0)], 1.3, CUFF, "leg")
            f.blob(foot[0] - 2.5, foot[1] + 1.0, 2.0, 2.6, BOOT, "leg", p=2.4)
            continue
        if pose.knelt:
            # The front thigh level out to the knee, the shin straight down.
            knee = (25.0, 57.5 + b)
            foot = (25.5, 77.5)
        f.capsule([(x, 56 + b), knee, foot], 2.6, SAGE, "leg", soft=0.6)
        if back:
            for y in range(61 + b, 65 + b):
                f.put(int(x - 2), y, "sage0", "leg")
            for xx in range(int(x - 2), int(x + 1)):
                f.put(xx, 61 + b, "sage0", "leg")
        else:
            kx, ky = int(knee[0]) - 1, int(knee[1]) - 1
            for yy in range(3):
                for xx in range(3):
                    f.put(kx + xx, ky + yy, GOLD[2] if (xx + yy) % 2 == 0 else GOLD[1], "mark")
        f.capsule([(foot[0] - 2.5, foot[1] + 0.5), (foot[0] + 2.5, foot[1] + 0.5)], 1.3, CUFF, "leg")
        boot(f, foot[0] + 0.5, foot[1] + 5.2)
    # The jumpsuit's top: buttons, a chest pocket, the belt, a pouch.
    f.blob(13.5, 47.5 + b + q * 0.4, 7.5 + q * 0.5, 9.5 - q * 0.4, SAGE, "thorax", p=3.0, soft=0.7)
    for y in range(43, 53, 3):
        f.put(13, y + b, GOLD[2], "mark")
    for xx in range(15, 19):
        f.put(xx, 43 + b, "sage0", "thorax")
        f.put(xx, 46 + b, "sage0", "thorax")
    for xx in (15, 18):
        f.put(xx, 44 + b, "sage0", "thorax")
        f.put(xx, 45 + b, "sage0", "thorax")
    for x in range(5, 23):
        if f.get(x, 54 + b) == "thorax":
            f.put(x, 54 + b, GOLD[1], "thorax")
            f.put(x, 55 + b, GOLD[0], "thorax")
    f.blob(13.5, 55 + b, 1.8, 1.4, GOLD, "mark", p=4)
    f.blob(6.0, 57 + b, 2.6, 2.6, GOLD, "hammer", p=3)
    # The neck and the collar round it, the head: a maroon hood round a
    # cream face, then the hat and antennae.
    d = pose.head_dx
    n, h = pose.nod + max(0, _whole(q * 0.7)), pose.hat - _whole(q * 0.7)
    lx, ly = _whole(pose.look[0]), _whole(pose.look[1])
    f.capsule([(13.5 + d, 34 + b + min(n, 3)), (13.5, 39 + b)], 1.8, MAROON, "head")
    for i in range(3):
        f.put(11 + i, 38 + b + i, "sage3", "thorax")
        f.put(16 - i, 38 + b + i, "sage3", "thorax")
        f.put(11 + i, 39 + b + i, "sage1", "thorax")
        f.put(16 - i, 39 + b + i, "sage1", "thorax")
    head = (14.0 + d, 25.0 + b + n, 11.0 + q * 0.7, 10.5 - q * 0.7)
    f.blob(*head, MAROON, "head", p=2.1)

    def in_head(x, y):
        u, v = (x + 0.5 - head[0]) / head[2], (y + 0.5 - head[1]) / head[3]
        return abs(u) ** 2.1 + abs(v) ** 2.1 <= 1

    f.blob(15.5 + d + lx * 0.5, 29 + b + n, 8.6 + q * 0.4, 7.0 - q * 0.3, CREAM, "head", keep=in_head, outline=False, soft=0.6)
    face(f, CHIP_FACE, 7 + d + lx, 21 + b + n + ly, pose.face)
    hat(f, 14 + d, 17 + b + n - h, 11.5, 9, (2 + d, 27 + d), panel=True)
    antennae(f, ((9 + d, 10), (19 + d, 10)), b + n - h, pose.antennae)
    if pose.far_front:
        far_arm()
    # The saw and the near arm.
    hx, hy = pose.near[1]
    if pose.tool is not None:
        saw(f, (hx, hy + b), pose.tool, pose.reach, pose.wobble)
    if pose.drill is not None:
        drill(f, (hx, hy + b), pose.drill, pose.spin)
        if pose.far_front:
            fx, fy = pose.far[1]
            f.blob(fx, fy + b, 1.8, 1.8, MAROON, "leg")
    sx, sy = CHIP_SHOULDERS[1]
    arm(f, (sx, sy + b), (pose.near[0][0], pose.near[0][1] + b), (hx, hy + b))
    if pose.prop:
        at = None if pose.prop_at is None else (pose.prop_at[0], pose.prop_at[1] + b)
        prop(f, pose.prop, (hx, hy + b), at)
        f.blob(hx, hy + b, 1.8, 1.8, MAROON, "leg")
        if pose.prop.startswith("blueprint"):
            fx, fy = pose.far[1]
            f.blob(fx, fy + b, 1.8, 1.8, MAROON, "leg")
    extras(f, pose)


# ---- Climbing a ladder, seen from behind ----------------------------------
#
# On the ladder an ant has its back to us: no face, the back of its hood
# and hat, its straps or seams, its gaster round over its seat and its
# hands up on the ladder's rails (`draw_ladder.py`: `RAILS` either side of
# its middle, which leans `SLANT` across a row up; rungs `RUNG` apart), one
# high and one low, the foot on the other side up a rung. `climb1` has its
# left hand up, `climb2` its right. Its feet stay on the ladder's middle.
#
# Running in with the ladder carried overhead between them, pointing away
# from us, they run with their backs to us in these too, swapping grips.
# Running out with it, toward us, they face us (`carry1` and `carry2`):
# beaming, a hand on each rail beside their heads (`carry_pose`: `CARRY`
# rows up from their feet, level), their feet running. Running off with
# nothing to carry (the movers, done), the same but their arms pumping
# (`dash1` and `dash2`: the hand opposite the raised foot forward, up by
# the chest and in, the other back, low and out by the hip).

RAILS = 12
RUNG = 9
SLANT = 10 / 90


def climb_pose(frame: str, middle: float, ground: int, reach: int):
    """Its hands (left, right) and how far up each foot is, for [frame]:
    the high hand [reach] rungs up from its feet, the low one a rung under
    it, on the rails either side of [middle], leaning with the ladder."""
    high, low = ground - reach * RUNG, ground - (reach - 1) * RUNG
    left_up = frame == "climb1"

    def on(side: int, y: float) -> tuple[float, float]:
        return (middle + side * RAILS + (ground - y) * SLANT, y)

    hands = (on(-1, high if left_up else low), on(1, low if left_up else high))
    feet = (0 if left_up else RUNG, RUNG if left_up else 0)
    return hands, feet


def back_boot(f: Figure, x, y) -> None:
    """A work boot from behind: its heel, round."""
    f.blob(x, y - 1.6, 3.4, 2.3, BOOT, "leg", p=2.3)


def draw_randy_climbing(f: Figure, frame: str) -> None:
    (lh, rh), (lf, rf) = climb_pose(frame, 17.5, 64, 5)
    # His arms reach up to the rails, behind his head.
    for (sx, sy), hand, out in ((RANDY_SHOULDERS[0], lh, -1), (RANDY_SHOULDERS[1], rh, 1)):
        elbow = ((sx + hand[0]) / 2 + out * 2, (sy + hand[1]) / 2 + 3)
        arm(f, (sx, sy), elbow, hand)
    # The seat of his trousers, his shirt's back and the straps crossing it.
    f.blob(17.5, 50.0, 10.5, 5.5, SAGE, "pants", p=2.3)
    f.blob(17.5, 40, 9.5, 6.5, SAGE, "thorax", p=2.6)
    for i in range(11):
        f.put(12 + i, 35 + i, "sage0", "thorax")
        f.put(23 - i, 35 + i, "sage0", "thorax")
    for x in range(5, 31):
        if f.get(x, 45) in ("thorax", "pants") or f.get(x, 46) in ("thorax", "pants"):
            f.put(x, 45, GOLD[1], "thorax")
            f.put(x, 46, GOLD[0], "thorax")
    # The pouches at his hips (his mallet's tucked away).
    f.blob(6.5, 48, 2.6, 2.6, GOLD, "hammer", p=3)
    f.blob(28.5, 48, 2.6, 2.6, GOLD, "hammer", p=3)
    # His gaster, round over his seat.
    f.blob(17.5, 50.5, 6.0, 5.0, MAROON, "gaster")
    # His stubby legs, one up a rung, and his boots' heels.
    for x, up in ((11.0, lf), (24.0, rf)):
        out = -1 if x < 17 else 1
        if up:
            f.capsule([(x, 53), (x + out * 2, 55)], 2.6, SAGE, "pants", soft=0.6)
            f.capsule([(x + out * 2 - 2, 55.5), (x + out * 2 + 2, 55.5)], 1.3, CUFF, "pants")
            back_boot(f, x + out * 2, 58.5)
        else:
            f.capsule([(x, 54), (x, 59)], 2.8, SAGE, "pants", soft=0.6)
            f.capsule([(x - 2, 59.5), (x + 2, 59.5)], 1.3, CUFF, "pants")
            back_boot(f, x, 64)
    # The back of his head, his hat and antennae.
    f.blob(17.5, 33.5, 4.0, 2.5, MAROON, "head")
    f.blob(17.0, 23.5, 13.5, 11.0, MAROON, "head", p=2.1)
    hat(f, 17, 15, 12, 9, (5, 29), way="back")
    antennae(f, ((12, 8), (22, 8)), 0, 0)


def draw_chip_climbing(f: Figure, frame: str) -> None:
    (lh, rh), (lf, rf) = climb_pose(frame, 14.0, 86, 7)
    # His arms up to the rails, behind his head.
    for (sx, sy), hand, out in ((CHIP_SHOULDERS[0], lh, -1), (CHIP_SHOULDERS[1], rh, 1)):
        elbow = ((sx + hand[0]) / 2 + out * 2, (sy + hand[1]) / 2 + 3)
        arm(f, (sx, sy), elbow, hand)
    # His long legs, one up a rung, the cuffs rolled, his boots' heels.
    for x, up in ((10.5, lf), (17.5, rf)):
        knee = (x + (-3 if x < 14 else 3) * (up > 0), 67 - up * 0.7)
        foot = (x, 80.5 - up)
        f.capsule([(x, 56), knee, foot], 2.6, SAGE, "leg", soft=0.6)
        f.capsule([(x - 2.5, foot[1]), (x + 2.5, foot[1])], 1.3, CUFF, "leg")
        back_boot(f, x, 86 - up)
    # The jumpsuit's back, its seam, the belt, his saw slung across it.
    f.blob(13.5, 47.5, 7.5, 9.5, SAGE, "thorax", p=3.0, soft=0.7)
    for y in range(41, 54):
        f.put(13, y, "sage0", "thorax")
    for x in range(5, 23):
        if f.get(x, 54) == "thorax":
            f.put(x, 54, GOLD[1], "thorax")
            f.put(x, 55, GOLD[0], "thorax")
    saw(f, (6, 42), (1, 0.75), 18)
    f.blob(21.5, 57, 2.6, 2.6, GOLD, "hammer", p=3)
    # His gaster, round over his seat.
    f.blob(14.0, 59.5, 6.0, 6.0, MAROON, "gaster")
    # His neck and collar, the back of his head, the hat and antennae.
    f.capsule([(13.5, 34), (13.5, 39)], 1.8, MAROON, "head")
    for x in range(9, 19):
        f.put(x, 38, "sage3", "thorax")
        f.put(x, 39, "sage1", "thorax")
    f.blob(14.0, 25.0, 11.0, 10.5, MAROON, "head", p=2.1)
    hat(f, 14, 17, 11.5, 9, (3, 25), way="back")
    antennae(f, ((9, 10), (19, 10)), 0, 0)


# Over the rim at the ladder's top, as onto a roof, still from behind:
# `over1` its hands down on the rail's top and the rim, it swings its leg
# on the rim's side (right, as drawn) up high and over; `over2` straddling
# the rim, that foot down on the moss, it pulls the other leg up after it,
# its arms out for balance. Its feet's middle is where `BuildVisit` has it
# along the step over.


def leg_up(f: Figure, hip, knee, foot, ramp, what, r=2.6) -> None:
    """A leg lifted over the rim, seen from behind: up from the hip to a
    high knee, its boot hanging under it."""
    f.capsule([hip, knee, foot], r, ramp, what, soft=0.6)
    f.capsule([(foot[0] - 2, foot[1]), (foot[0] + 2, foot[1])], 1.3, CUFF, what)
    f.blob(foot[0] + 0.5, foot[1] + 2.6, 3.0, 2.2, BOOT, "leg", p=2.3)


def draw_randy_over(f: Figure, frame: str) -> None:
    first = frame == "over1"
    # Leaning toward the rim, then over it.
    d = 1 if first else 2
    if first:
        hands = ((6.0, 58.0), (35.0, 59.0))
    else:
        hands = ((0.0, 36.0), (37.0, 38.0))
    for (sx, sy), hand, out in ((RANDY_SHOULDERS[0], hands[0], -1), (RANDY_SHOULDERS[1], hands[1], 1)):
        sx += d
        elbow = ((sx + hand[0]) / 2 + out * 3, (sy + hand[1]) / 2 - (1 if first else 3))
        arm(f, (sx, sy), elbow, hand)
    f.blob(17.5 + d, 50.0, 10.5, 5.5, SAGE, "pants", p=2.3)
    f.blob(17.5 + d, 40, 9.5, 6.5, SAGE, "thorax", p=2.6)
    for i in range(11):
        f.put(12 + d + i, 35 + i, "sage0", "thorax")
        f.put(23 + d - i, 35 + i, "sage0", "thorax")
    for x in range(5, 33):
        if f.get(x, 45) in ("thorax", "pants") or f.get(x, 46) in ("thorax", "pants"):
            f.put(x, 45, GOLD[1], "thorax")
            f.put(x, 46, GOLD[0], "thorax")
    f.blob(6.5 + d, 48, 2.6, 2.6, GOLD, "hammer", p=3)
    f.blob(28.5 + d, 48, 2.6, 2.6, GOLD, "hammer", p=3)
    f.blob(17.5 + d, 50.5, 6.0, 5.0, MAROON, "gaster")
    if first:
        # The left foot still on the rung; the right swung up and over.
        f.capsule([(11.0, 54), (11.0, 59)], 2.8, SAGE, "pants", soft=0.6)
        f.capsule([(9.0, 59.5), (13.0, 59.5)], 1.3, CUFF, "pants")
        back_boot(f, 11.0, 64)
        leg_up(f, (25.0 + d, 52.0), (32.0, 47.0), (35.0, 53.0), SAGE, "pants", r=2.8)
    else:
        # The right foot down on the moss; the left pulled up after it.
        f.capsule([(25.0, 54), (26.0, 59)], 2.8, SAGE, "pants", soft=0.6)
        f.capsule([(24.0, 59.5), (28.0, 59.5)], 1.3, CUFF, "pants")
        back_boot(f, 26.0, 64)
        leg_up(f, (11.0 + d, 52.0), (4.0, 47.0), (2.0, 53.0), SAGE, "pants", r=2.8)
    f.blob(17.5 + d, 33.5, 4.0, 2.5, MAROON, "head")
    f.blob(17.0 + d + 1, 23.5, 13.5, 11.0, MAROON, "head", p=2.1)
    hat(f, 18 + d, 15, 12, 9, (6 + d, 30 + d), way="back")
    antennae(f, ((13 + d, 8), (23 + d, 8)), 0, 1 if first else -1)


def draw_chip_over(f: Figure, frame: str) -> None:
    first = frame == "over1"
    d = 1 if first else 2
    if first:
        hands = ((2.0, 72.0), (28.0, 61.0))
    else:
        hands = ((-6.0, 44.0), (33.0, 40.0))
    for (sx, sy), hand, out in ((CHIP_SHOULDERS[0], hands[0], -1), (CHIP_SHOULDERS[1], hands[1], 1)):
        sx += d
        elbow = ((sx + hand[0]) / 2 + out * 3, (sy + hand[1]) / 2 - (1 if first else 3))
        arm(f, (sx, sy), elbow, hand)
    if first:
        # His left foot on the rung, the right swung up and over.
        x = 10.5
        f.capsule([(x, 56), (x, 67), (x, 80.5)], 2.6, SAGE, "leg", soft=0.6)
        f.capsule([(x - 2.5, 80.5), (x + 2.5, 80.5)], 1.3, CUFF, "leg")
        back_boot(f, x, 86)
        leg_up(f, (17.5 + d, 56.0), (27.0, 63.0), (31.0, 73.0), SAGE, "leg")
    else:
        x = 20.5
        f.capsule([(17.5 + d, 56), (x, 67), (x, 80.5)], 2.6, SAGE, "leg", soft=0.6)
        f.capsule([(x - 2.5, 80.5), (x + 2.5, 80.5)], 1.3, CUFF, "leg")
        back_boot(f, x, 86)
        leg_up(f, (10.5 + d, 56.0), (1.0, 63.0), (-2.0, 73.0), SAGE, "leg")
    f.blob(13.5 + d, 47.5, 7.5, 9.5, SAGE, "thorax", p=3.0, soft=0.7)
    for y in range(41, 54):
        f.put(13 + d, y, "sage0", "thorax")
    for x in range(5, 25):
        if f.get(x, 54) == "thorax":
            f.put(x, 54, GOLD[1], "thorax")
            f.put(x, 55, GOLD[0], "thorax")
    saw(f, (6 + d, 42), (1, 0.75), 18)
    f.blob(21.5 + d, 57, 2.6, 2.6, GOLD, "hammer", p=3)
    f.blob(14.0 + d, 59.5, 6.0, 6.0, MAROON, "gaster")
    f.capsule([(13.5 + d + 1, 34), (13.5 + d, 39)], 1.8, MAROON, "head")
    for x in range(9 + d, 19 + d):
        f.put(x, 38, "sage3", "thorax")
        f.put(x, 39, "sage1", "thorax")
    f.blob(15.0 + d, 25.0, 11.0, 10.5, MAROON, "head", p=2.1)
    hat(f, 15 + d, 17, 11.5, 9, (4 + d, 26 + d), way="back")
    antennae(f, ((10 + d, 10), (20 + d, 10)), 0, 1 if first else -1)


# How high their hands are, carrying the ladder: rows above their feet.
CARRY = {"ant_randy": 42, "ant_chip": 62}


def carry_pose(frame: str, middle: float, ground: int, lift: int, shoulders=None):
    """Its hands (left, right), level on the rails either side of
    [middle], [lift] up from its feet, and how far up each foot is,
    running: `carry1` the left up, `carry2` the right. A dash (`dash1`,
    `dash2`, the same feet) pumps its arms from its [shoulders] instead."""
    feet = (4, 0) if frame in ("carry1", "dash1") else (0, 4)
    if frame.startswith("dash"):
        (lx, ly), (rx, ry) = shoulders
        forward_right = feet[0] > 0
        fore = lambda sx, sy, out: (sx - out * 1.5, sy + 6)
        back = lambda sx, sy, out: (sx + out * 3, sy + 13)
        left = back(lx, ly, -1) if forward_right else fore(lx, ly, -1)
        right = fore(rx, ry, 1) if forward_right else back(rx, ry, 1)
        return (left, right), feet
    y = ground - lift
    hands = ((middle - RAILS, y), (middle + RAILS, y))
    return hands, feet


def draw_randy_carrying(f: Figure, frame: str) -> None:
    """Randy running toward us, the ladder overhead: his face, his bib and
    buckles, his belt and pouches."""
    (lh, rh), (lf, rf) = carry_pose(frame, 17.5, 64, CARRY["ant_randy"], RANDY_SHOULDERS)
    b = -1 if max(lf, rf) else 0
    if frame.startswith("dash"):
        lh, rh = (lh[0], lh[1] + b), (rh[0], rh[1] + b)
    for (sx, sy), hand, out in ((RANDY_SHOULDERS[0], lh, -1), (RANDY_SHOULDERS[1], rh, 1)):
        elbow = ((sx + hand[0]) / 2 + out * 3, (sy + hand[1]) / 2 + (0 if frame.startswith("dash") else 2))
        arm(f, (sx, sy + b), elbow, hand)
    # His stubby legs running, his boots' toes toward us.
    for x, up in ((11.5, lf), (23.5, rf)):
        f.capsule([(x, 54 + b), (x, 58.5 - up)], 2.8, SAGE, "pants", soft=0.6)
        f.capsule([(x - 2, 58.5 - up), (x + 2, 58.5 - up)], 1.3, CUFF, "pants")
        f.blob(x, 62 - up, 3.4, 2.4, BOOT, "leg", p=2.3)
    # Round baggy trousers, split between the legs.
    f.blob(17.5, 50.5 + b, 11.5, 6.2, SAGE, "pants", p=2.3)
    for y in range(53 + b, 57 + b):
        f.put(17, y, OUTLINE, "outline")
    # The shirt, the bib and its patch, the straps' buckles.
    f.blob(17.5, 40 + b, 9.5, 6.5, SAGE, "thorax", p=2.6)
    for x in range(12, 24):
        f.put(x, 35 + b, "sage0", "thorax")
    for y in range(35 + b, 45 + b):
        f.put(12, y, "sage0", "thorax")
        f.put(23, y, "sage0", "thorax")
    for x, y, c in ((17, 38, "cream1"), (18, 38, "cream1"), (17, 39, "cream0"), (18, 39, "cream0")):
        f.put(x, y + b, c, "thorax")
    for x0 in (12, 22):
        for dx in range(2):
            for dy in range(2):
                f.put(x0 + dx, 35 + b + dy, GOLD[2] if dy == 0 else GOLD[1], "mark")
    # The belt and its buckle, the pouches at his hips.
    for x in range(5, 31):
        if f.get(x, 45 + b) in ("thorax", "pants") or f.get(x, 46 + b) in ("thorax", "pants"):
            f.put(x, 45 + b, GOLD[1], "thorax")
            f.put(x, 46 + b, GOLD[0], "thorax")
    f.blob(17.5, 46 + b, 2.2, 1.6, GOLD, "mark", p=4)
    f.put(17, 46 + b, "bark8", "mark")
    f.blob(6.5, 49 + b, 2.6, 2.6, GOLD, "hammer", p=3)
    f.blob(28.5, 49 + b, 2.6, 2.6, GOLD, "hammer", p=3)
    # His head, his face to us, beaming, his hat and antennae.
    head = (17.5, 23.5 + b, 13.5, 11.0)
    f.blob(*head, MAROON, "head", p=2.1)

    def in_head(x, y):
        u, v = (x + 0.5 - head[0]) / head[2], (y + 0.5 - head[1]) / head[3]
        return abs(u) ** 2.1 + abs(v) ** 2.1 <= 1

    f.blob(17.5, 27 + b, 10.5, 7.8, CREAM, "head", keep=in_head, outline=False, soft=0.6)
    face(f, RANDY_FACE, 7, 18 + b, "happy")
    hat(f, 17.5, 15 + b, 12, 9, (5.5, 29.5), way="front")
    antennae(f, ((12, 8), (23, 8)), b, 1 if lf else -1)
    # His hands, on the rails.
    for hand in (lh, rh):
        f.blob(hand[0], hand[1], 1.8, 1.8, MAROON, "leg")


def draw_chip_carrying(f: Figure, frame: str) -> None:
    """Chip running toward us, the ladder overhead: his face, his collar,
    buttons and pocket, his belt, his patched knee."""
    (lh, rh), (lf, rf) = carry_pose(frame, 14.0, 86, CARRY["ant_chip"], CHIP_SHOULDERS)
    b = -1 if max(lf, rf) else 0
    if frame.startswith("dash"):
        lh, rh = (lh[0], lh[1] + b), (rh[0], rh[1] + b)
    for (sx, sy), hand, out in ((CHIP_SHOULDERS[0], lh, -1), (CHIP_SHOULDERS[1], rh, 1)):
        elbow = ((sx + hand[0]) / 2 + out * 3, (sy + hand[1]) / 2 + (0 if frame.startswith("dash") else 2))
        arm(f, (sx, sy + b), elbow, hand)
    # His long legs running, the near knee patched, cuffs and boots.
    for x, up, patch in ((10.5, lf, False), (17.5, rf, True)):
        knee = (x, 67 - up * 0.8 + b)
        foot = (x, 80.5 - up)
        f.capsule([(x, 56 + b), knee, foot], 2.6, SAGE, "leg", soft=0.6)
        if patch:
            kx, ky = int(knee[0]) - 1, int(knee[1]) - 1
            for yy in range(3):
                for xx in range(3):
                    f.put(kx + xx, ky + yy, GOLD[2] if (xx + yy) % 2 == 0 else GOLD[1], "mark")
        f.capsule([(x - 2.5, foot[1]), (x + 2.5, foot[1])], 1.3, CUFF, "leg")
        f.blob(x, 84 - up, 3.4, 2.4, BOOT, "leg", p=2.3)
    # The jumpsuit, its buttons and pocket, the belt.
    f.blob(13.5, 47.5 + b, 7.5, 9.5, SAGE, "thorax", p=3.0, soft=0.7)
    for y in range(43, 53, 3):
        f.put(13, y + b, GOLD[2], "mark")
    for xx in range(16, 20):
        f.put(xx, 44 + b, "sage0", "thorax")
        f.put(xx, 47 + b, "sage0", "thorax")
    for yy in (45, 46):
        f.put(16, yy + b, "sage0", "thorax")
        f.put(19, yy + b, "sage0", "thorax")
    for x in range(5, 23):
        if f.get(x, 54 + b) == "thorax":
            f.put(x, 54 + b, GOLD[1], "thorax")
            f.put(x, 55 + b, GOLD[0], "thorax")
    f.blob(13.5, 55 + b, 1.8, 1.4, GOLD, "mark", p=4)
    # His neck and collar, his head, his face to us, his hat and antennae.
    f.capsule([(13.5, 34 + b), (13.5, 39 + b)], 1.8, MAROON, "head")
    for i in range(3):
        for c, dy in (("sage3", 0), ("sage1", 1)):
            f.put(9 + i, 38 + i + dy + b, c, "thorax")
            f.put(18 - i, 38 + i + dy + b, c, "thorax")
    head = (14.0, 25.0 + b, 11.0, 10.5)
    f.blob(*head, MAROON, "head", p=2.1)

    def in_head(x, y):
        u, v = (x + 0.5 - head[0]) / head[2], (y + 0.5 - head[1]) / head[3]
        return abs(u) ** 2.1 + abs(v) ** 2.1 <= 1

    f.blob(14.0, 29 + b, 8.6, 7.0, CREAM, "head", keep=in_head, outline=False, soft=0.6)
    face(f, CHIP_FACE, 6, 21 + b, "happy" if frame.startswith("dash") else "sheepish")
    hat(f, 14, 17 + b, 11.5, 9, (2.5, 25.5), panel=True, way="front")
    antennae(f, ((9, 10), (19, 10)), b, 1 if lf else -1)
    for hand in (lh, rh):
        f.blob(hand[0], hand[1], 1.8, 1.8, MAROON, "leg")
    # Puffing a little at the back end: a bead of sweat flying off.
    if not frame.startswith("dash"):
        f.stamp(EXTRAS["sweat"][0], 26 if lf else 27, 17 + b if lf else 15 + b, EXTRA_KEY)


CLIMBS = ("climb1", "climb2", "over1", "over2", "carry1", "carry2", "dash1", "dash2")


# Each ant: its drawing, its climbing and carrying drawings, its poses, and its feet's middle and row in its
# figure (put on its manifest's `foot`).
CREW = {
    "ant_randy": (draw_randy, {"climb": draw_randy_climbing, "over": draw_randy_over, "carry": draw_randy_carrying}, RANDY, 17.5, 64),
    "ant_chip": (draw_chip, {"climb": draw_chip_climbing, "over": draw_chip_over, "carry": draw_chip_carrying}, CHIP, 14.0, 86),
}


# How many frames to a row of its sheet: a texture no wider than any phone
# can hold. Each look (facing right, left, each wearing its headlamp) starts
# a row of its own (`VisitorKind.columns`).
COLUMNS = 56


def hand_of(who: str, frame: str) -> tuple[float, float] | None:
    """Where its near hand is from its feet in [frame], facing right,
    leaning and all, for the props the game draws to it."""
    _, _, poses, middle, ground = CREW[who]
    pose = poses.get(frame)
    if pose is None:
        return None
    hip, shoulder = (RANDY_HIP, RANDY_SHOULDERS[0][1]) if who == "ant_randy" else (CHIP_HIP, CHIP_SHOULDERS[0][1])
    hx, hy = pose.near[1]
    fx = json.load(open(ROOT / f"assets/content/visitors/{who}.json"))["foot"][0]
    x = hx + leant(pose.lean, hip, shoulder, hy) + round(fx - middle) - fx
    return (_whole(x * 2) / 2, _whole((hy + pose.bob - ground) * 2) / 2)


def sync_frames(who: str) -> None:
    """Lists [who]'s frames in its manifest: those it has, in their places,
    then any new pose."""
    path = ROOT / f"assets/content/visitors/{who}.json"
    text = path.read_text()
    poses = CREW[who][2]
    was = json.loads(text)["frames"]
    have = [f for f in was if f in poses or f in CLIMBS]
    have += [f for f in (*poses, *CLIMBS) if f not in have]
    if have == was:
        return
    rows, line = [], ""
    for f in have:
        bit = json.dumps(f) + ", "
        if len(line) + len(bit) > 92:
            rows.append(line.rstrip())
            line = ""
        line += bit
    rows.append(line.rstrip(", "))
    block = '"frames": [\n' + "\n".join("    " + r for r in rows) + "\n  ]"
    path.write_text(re.sub(r'"frames": \[.*?\]', lambda _: block, text, count=1, flags=re.S))
    print(f"listed {len(have)} frames in {path.name}")


def draw_look(job):
    """One look of an ant (facing left or not, its headlamp on or not):
    each of its frames' colors, parts and headlamp spot."""
    who, frames, (W, H), at, left, lamp = job
    draw, climbing = CREW[who][:2]
    rgba = {"": b"\0\0\0\0"} | {n: bytes.fromhex(h.lstrip("#")) + b"\xff" for n, h in PAL.items()}
    cells = []
    for frame in frames:
        fig = Figure((W, H), at, left, lamp)
        if frame in CLIMBS:
            climbing["carry" if frame.startswith("dash") else frame[:-1]](fig, frame)
        else:
            draw(fig, frame)
        cells.append((
            b"".join(rgba[n] for line in fig.color for n in line),
            bytes(PARTS.index(p) * 20 for line in fig.part for p in line),
            fig.lamp_at,
        ))
    return left, lamp, cells


def write(who: str) -> dict[str, tuple[float, float, str]]:
    """Writes [who]'s sheet and parts, and returns where its headlamp is in
    each frame, facing right (`headlamp`)."""
    sync_frames(who)
    manifest = json.load(open(ROOT / f"assets/content/visitors/{who}.json"))
    _, _, poses, middle, ground = CREW[who]
    frames = manifest["frames"]
    if set(frames) != set(poses) | set(CLIMBS):
        raise SystemExit(f"{who}.json's frames must be its poses and {CLIMBS}: {sorted(poses)}")
    W, H = manifest["size"]
    fx, fy = manifest["foot"]
    at = (round(fx - middle), fy - ground)
    columns = min(COLUMNS, len(frames))
    rows = -(-len(frames) // columns)
    sheet = Image.new("RGBA", (W * columns, H * 4 * rows), (0, 0, 0, 0))
    parts = Image.new("L", sheet.size, 0)
    lamps = {}
    # Each look on its own, side by side: they don't depend on each other.
    with ProcessPoolExecutor(4) as pool:
        looks = pool.map(draw_look, [(who, frames, (W, H), at, left, lamp) for lamp in (False, True) for left in (False, True)])
    for row, (left, lamp, cells) in enumerate(looks):
        for i, (frame, (color, part, spot)) in enumerate(zip(frames, cells)):
            xy = (i % columns * W, (row * rows + i // columns) * H)
            sheet.paste(Image.frombytes("RGBA", (W, H), color), xy)
            parts.paste(Image.frombytes("L", (W, H), part), xy)
            if lamp and not left:
                lamps[frame] = spot
    sheet.save(ROOT / f"art/source/visitor_{who}.png")
    parts.save(ROOT / f"art/source/visitor_{who}_parts.png")
    print(f"wrote art/source/visitor_{who}.png and its parts")
    return lamps


def write_spots(spots: dict[str, dict[str, tuple[float, float, str]]]) -> None:
    lines = [
        "// GENERATED by art/source/draw_carpenter_ants.py. Do not edit by hand:",
        "// change its headlamp and rerun it.",
        "",
        "import 'headlamp.dart';",
        "",
        "/// Where each ant's headlamp is in each frame, facing right, on its",
        "/// canvas: its lens's middle, and which way it shines.",
        "const headlampSpots = <String, Map<String, HeadlampSpot>>{",
    ]
    for who, lamps in spots.items():
        lines.append(f"  '{who}': {{")
        lines += [f"    '{k}': HeadlampSpot({x:g}, {y:g}, HeadlampWay.{way})," for k, (x, y, way) in lamps.items()]
        lines.append("  },")
    lines += ["};", ""]
    (ROOT / "lib/world/headlamp_spots.dart").write_text("\n".join(lines))
    print("wrote lib/world/headlamp_spots.dart")


def main() -> None:
    write_spots({who: write(who) for who in CREW})


if __name__ == "__main__":
    main()
