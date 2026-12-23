"""Writes the storyboard's pictures and frame data from the game's art.

    python docs/ant-build-story/make_assets.py

The planter round the front middle plot (`bg.png`, the room and the art
together, unlit), each carpenter ant's sheet (its frames facing right, then
left, as `art/source/draw_carpenter_ants.py` draws them) and each thing's,
and `frames.js` (`window.FRAMES`): each one's size, foot and frames. Rerun
after redrawing the ants or a thing.
"""

from __future__ import annotations

import json
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
OUT = Path(__file__).resolve().parent / "img"

# The part of the jar shown: art pixels, round the front middle plot.
VIEW = (30, 450, 250, 602)


def main() -> None:
    OUT.mkdir(exist_ok=True)
    room = Image.open(ROOT / "assets/images/room.png").convert("RGBA")
    art = Image.open(ROOT / "assets/images/terrarium.png").convert("RGBA")
    jar = room.copy()
    jar.alpha_composite(art, (40, 160))
    x0, y0, x1, y1 = VIEW
    jar.crop((x0 + 40, y0 + 160, x1 + 40, y1 + 160)).save(OUT / "bg.png")
    data = {"view": VIEW, "ants": {}, "things": {}}
    for thing in ("trampoline", "bed", "waterfall"):
        Image.open(ROOT / f"assets/images/things/{thing}.png").save(OUT / f"{thing}.png")
        m = json.load(open(ROOT / f"assets/content/things/{thing}.json"))
        data["things"][thing] = {k: m[k] for k in ("size", "foot", "frames")}
    for who in ("ant_randy", "ant_chip"):
        m = json.load(open(ROOT / f"assets/content/visitors/{who}.json"))
        Image.open(ROOT / f"art/source/visitor_{who}.png").save(OUT / f"{who}.png")
        data["ants"][who] = {k: m[k] for k in ("size", "foot", "frames")}
    # As a script, so the page opens straight from the file.
    open(OUT / "frames.js", "w").write("window.FRAMES = " + json.dumps(data) + ";\n")
    print("wrote", ", ".join(sorted(p.name for p in OUT.iterdir())))


if __name__ == "__main__":
    main()
