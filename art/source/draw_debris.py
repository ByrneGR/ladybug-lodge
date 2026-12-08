"""Draws the debris the rake sweeps, from data, on the palette.

    python art/source/draw_debris.py [--preview <dir>]

Each kind (`KINDS`, a manifest in `assets/content/debris/`) is a few looks
of one canvas, its manifest's `size`, side by side: a dried leaf, a twig
and a bit of a dried fern frond, lying flat on the moss in the jar's 3/4
view, so they're wide and low. They're in the dried fern's colors (dirt's
tans, bark's browns, outlined in `bark3`, as `fern_overgrown.png`'s dried
fronds are), so they read as litter and stand off the moss. Lit from the
upper left like everything else: light on their upper edges, shade under.
Writes `art/source/debris_<kind>.png`; `art/pipeline/build_debris.py` checks
it onto the palette and builds its maps. Rerun both after changing one here.
"""

from __future__ import annotations

import json
import sys
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
PAL = {c["name"]: c["hex"] for c in json.load(open(ROOT / "art/palette/palette.json"))["colors"]}

# A dried leaf, lying on its side: light upper edge, its midrib, shade under.
LEAF_KEYS = {"o": "bark3", "L": "dirt5", "M": "dirt4", "D": "dirt2", "r": "dirt1", "x": "bark4"}
LEAF = [
    [
        "....ooooo.....",
        "..ooLLLLLooo..",
        ".oLLLLLLLMMoo.",
        "xrrrrrrrrrrrMo",
        ".oMMMDDDDDDoo.",
        "..ooDDDDooo...",
        "....oooo......",
    ],
    [
        ".....oooo.....",
        "...ooMMLLoo...",
        "..oMMLLLLLLoo.",
        "oMrrrrrrrrrrxx",
        ".ooDDDMMMMMo..",
        "...ooDDDDoo...",
        ".....oooo.....",
    ],
]

# A twig: bark, lit along its top, with a little fork.
TWIG_KEYS = {"o": "bark2", "H": "bark8", "B": "bark5", "S": "bark3"}
TWIG = [
    [
        "........oooooo..",
        ".....oooHHHBBSoo",
        "..oooHHBBSSSooo.",
        "ooHHBBSSoooo....",
        "oSSSoooo........",
        "oooo............",
    ],
    [
        "oooooo..........",
        "oHHHBBoooooo....",
        "oSSSSBHHHHBBoooo",
        ".ooooSSSSSSSBBSo",
        ".....ooooooooooo",
        "................",
    ],
]

# A bit of dried fern frond: tan leaflets along a brown stalk.
FROND_KEYS = {"o": "bark3", "L": "dirt5", "M": "dirt3", "D": "dirt1", "s": "bark5"}
FROND = [
    [
        "..o..o..o...",
        ".oLooLooMo..",
        "oLMoLMoMDo..",
        "ssssssssssso",
        ".oMDoMDoDo..",
        "..oo.oo.oo..",
    ],
    [
        "...o..o..o..",
        "..oLooLooLo.",
        "..oMLoMLoMDo",
        "osssssssssss",
        "..oMDoMDoDo.",
        "...oo.oo.oo.",
    ],
]

# Each kind's looks and their colors. Keep in step with the manifests'
# `size` and `looks`.
KINDS = {"leaf": (LEAF, LEAF_KEYS), "twig": (TWIG, TWIG_KEYS), "frond": (FROND, FROND_KEYS)}


def rgb(name: str) -> tuple[int, int, int]:
    h = PAL[name]
    return tuple(int(h[i : i + 2], 16) for i in (1, 3, 5))


def sheet(looks: list[list[str]], keys: dict[str, str]) -> Image.Image:
    """The looks side by side, one art pixel per pixel. Exits if a look's
    rows aren't all its canvas's width, or the looks differ in size."""
    h, w = len(looks[0]), len(looks[0][0])
    out = Image.new("RGBA", (w * len(looks), h), (0, 0, 0, 0))
    for i, look in enumerate(looks):
        if len(look) != h or any(len(row) != w for row in look):
            sys.exit(f"every look must be {w} x {h}")
        for y, row in enumerate(look):
            for x, k in enumerate(row):
                if k != ".":
                    out.putpixel((i * w + x, y), (*rgb(keys[k]), 255))
    return out


def main() -> None:
    preview = Path(sys.argv[sys.argv.index("--preview") + 1]) if "--preview" in sys.argv else None
    for kind, (looks, keys) in KINDS.items():
        image = sheet(looks, keys)
        path = ROOT / f"art/source/debris_{kind}.png"
        image.save(path)
        print(f"wrote {path.relative_to(ROOT)}")
        if preview:
            preview.mkdir(parents=True, exist_ok=True)
            moss = Image.open(ROOT / "assets/images/terrarium.png").convert("RGBA")
            bg = moss.crop((150, 370, 150 + image.width + 8, 370 + image.height + 8))
            bg.alpha_composite(image, (4, 4))
            bg.resize((bg.width * 10, bg.height * 10), Image.NEAREST).save(preview / f"debris_{kind}.png")


if __name__ == "__main__":
    main()
