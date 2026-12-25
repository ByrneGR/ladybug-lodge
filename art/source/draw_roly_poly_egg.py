"""Draws the Roly Poly's egg sheet, on the palette, at fine pixels.

    ../ladybug-lodge/.venv/bin/python art/source/draw_roly_poly_egg.py [--big preview.png]

The second egg the courier brings: the ladybug's egg (`draw_ladybug_egg.py`,
which draws it: the same size, frames and parts) in the Roly Poly's slate,
with two bowed seams across its lower half like the plates of its shell in
place of the ladybug's dots. Writes `art/source/roly_poly_egg.png` and its
parts sheet. Rerun it, then `art/pipeline/build_critters.py`, after changing
it or the ladybug's.
"""

import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

import draw_ladybug_egg as egg  # noqa: E402

egg.NAME = "roly_poly_egg"
egg.CREAM = ["slate0", "slate1", "slate2", "slate3"]
egg.SHINE = "slate4"
egg.DOTS = []
egg.SEAMS = [0.05, 0.42]
egg.SEAM_BOW = 2.6
egg.SEAM = ["slate0"]
egg.CRUMBS = [(7, 14, "slate2"), (8, 12, "slate3"), (24, 11, "slate2"),
              (25, 14, "slate1"), (6, 9, "slate2")]

if __name__ == "__main__":
    egg.main()
