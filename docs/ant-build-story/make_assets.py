"""Writes the storyboard's pictures and frame data from the game's art.

    python docs/ant-build-story/make_assets.py

The planter round the front middle plot (`bg.png`, the room and the art
together, unlit), each carpenter ant's sheet (its frames facing right, then
left, as `art/source/draw_carpenter_ants.py` draws them) and the
trampoline's, and `frames.js` (`window.FRAMES`): each ant's size, foot, frames and, for
each pose, where its near hand is from its feet (facing right), so the
tape can run from hand to hand. Rerun after redrawing the ants.
"""

from __future__ import annotations

import importlib.util
import json
import sys
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
OUT = Path(__file__).resolve().parent / "img"

# The part of the jar shown: art pixels, round the front middle plot.
VIEW = (30, 450, 250, 602)

spec = importlib.util.spec_from_file_location("ants", ROOT / "art/source/draw_carpenter_ants.py")
ants = importlib.util.module_from_spec(spec)
sys.modules["ants"] = ants
spec.loader.exec_module(ants)


def main() -> None:
    OUT.mkdir(exist_ok=True)
    room = Image.open(ROOT / "assets/images/room.png").convert("RGBA")
    art = Image.open(ROOT / "assets/images/terrarium.png").convert("RGBA")
    jar = room.copy()
    jar.alpha_composite(art, (40, 160))
    x0, y0, x1, y1 = VIEW
    jar.crop((x0 + 40, y0 + 160, x1 + 40, y1 + 160)).save(OUT / "bg.png")
    Image.open(ROOT / "art/source/thing_trampoline.png").save(OUT / "trampoline.png")
    data = {"view": VIEW, "ants": {}}
    for who, poses, middle, ground in (
        ("ant_randy", ants.RANDY, 17.5, 64),
        ("ant_chip", ants.CHIP, 14.0, 86),
    ):
        m = json.load(open(ROOT / f"assets/content/visitors/{who}.json"))
        Image.open(ROOT / f"art/source/visitor_{who}.png").save(OUT / f"{who}.png")
        fx, fy = m["foot"]
        at = (round(fx - middle), fy - ground)
        hands = {}
        for name, pose in poses.items():
            hx, hy = pose.near[1]
            hands[name] = [hx + at[0] - fx, hy + pose.bob + at[1] - fy]
        data["ants"][who] = {"size": m["size"], "foot": m["foot"], "frames": m["frames"], "hands": hands}
    # As a script, so the page opens straight from the file.
    open(OUT / "frames.js", "w").write("window.FRAMES = " + json.dumps(data) + ";\n")
    print("wrote", ", ".join(sorted(p.name for p in OUT.iterdir())))


if __name__ == "__main__":
    main()
