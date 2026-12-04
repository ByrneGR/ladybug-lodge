"""Snaps a sprite's colors to the game palette (art/palette/palette.json).

    python art/pipeline/lock_palette.py in.png out.png

Every opaque pixel becomes its nearest palette color; alpha is kept as fully
on or off (anything under 50% becomes clear), so new plants, critters and
props stay in the same colors as the terrarium.
"""

import sys

import numpy as np
from PIL import Image

from build_background import load_palette


def main() -> None:
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    img = np.asarray(Image.open(sys.argv[1]).convert("RGBA")).copy()
    palette = load_palette().astype(float)
    rgb = img[..., :3].reshape(-1, 3).astype(float)
    nearest = ((rgb[:, None, :] - palette[None]) ** 2).sum(-1).argmin(1)
    img[..., :3] = palette[nearest].reshape(img.shape[:2] + (3,)).astype(np.uint8)
    img[..., 3] = np.where(img[..., 3] >= 128, 255, 0)
    Image.fromarray(img).save(sys.argv[2])


if __name__ == "__main__":
    main()
