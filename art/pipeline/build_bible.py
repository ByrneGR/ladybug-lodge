"""Writes the design bible's pictures (docs/design-bible/) from the game's assets.

Run from the repo root after the map, the ladybug or the mushroom changes:

    .venv/bin/python art/pipeline/build_bible.py

- map.png: the lodge (terrarium.png) over its room, as the game lays them
  out (TerrariumArt.roomOrigin), 2x.
- ladybug.png: the ladybug's rest frame (its sheet's first cell), 6x.
- mushroom_stages.png: the mushroom's four stages on their soil patch, 6x.

Every picture is scaled by whole numbers, nearest neighbour, so each game
pixel stays a crisp square. The plant_ideas pictures are references, not built here.
"""

import json
from pathlib import Path

from PIL import Image

OUT = Path('docs/design-bible')
IMAGES = Path('assets/images')
CONTENT = Path('assets/content')

ROOM_ORIGIN = (40, 160)  # -TerrariumArt.roomOrigin: the art's place in the room.
MAP_SCALE = 2
SPRITE_SCALE = 6
STAGE_GAP = 8


def load(path):
    return Image.open(path).convert('RGBA')


def scaled(image, factor):
    return image.resize((image.width * factor, image.height * factor), Image.NEAREST)


def build_map():
    canvas = load(IMAGES / 'room.png')
    canvas.alpha_composite(load(IMAGES / 'terrarium.png'), ROOM_ORIGIN)
    scaled(canvas, MAP_SCALE).save(OUT / 'map.png')


def build_ladybug():
    manifest = json.loads((CONTENT / 'critters/ladybug.json').read_text())
    stage = manifest['stages'][-1]
    width, height = stage['size']
    rest = load(IMAGES / f"critters/{stage['sheet']}.png").crop((0, 0, width, height))
    scaled(rest, SPRITE_SCALE).save(OUT / 'ladybug.png')


def build_mushroom():
    plant = json.loads((CONTENT / 'plants/mushroom.json').read_text())
    patch = json.loads((CONTENT / 'soil_patches/soil_patch.json').read_text())
    width = plant['size'][0]
    soil = load(IMAGES / 'plants/soil_patch.png')
    soil_top = plant['foot'][1] - patch['foot'][1]
    stages = plant['stages']
    strip = Image.new(
        'RGBA',
        (len(stages) * width + (len(stages) - 1) * STAGE_GAP, soil_top + soil.height),
        (0, 0, 0, 0),
    )
    for i, stage in enumerate(stages):
        x = i * (width + STAGE_GAP)
        strip.alpha_composite(soil, (x, soil_top))
        strip.alpha_composite(load(IMAGES / f"plants/{stage['name']}.png"), (x, 0))
    scaled(strip, SPRITE_SCALE).save(OUT / 'mushroom_stages.png')


if __name__ == '__main__':
    OUT.mkdir(parents=True, exist_ok=True)
    build_map()
    build_ladybug()
    build_mushroom()
