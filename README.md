# Little Critters

A cozy pixel-art bug nursery for iOS and Android. Raise named bugs (ladybug, ant, caterpillar, bee, butterfly) in a glass terrarium. Dewdrops are the only currency, and nothing dies or gets punished for missed visits.

This is v2: new art style, new rules. v1 lives at ByrneGR/little-critters and is used only as a parts bin.

## Running

```sh
flutter pub get
flutter run                       # phone or simulator
flutter analyze && flutter test   # before every commit
```

The terrarium is empty for now: the background, its light (a shader lights the art through a normal map, stepping each color along the palette; then a soft bloom and a color grade over the whole frame) and the map that plants and critters will use. In debug builds the layers button (top right) shows the walk paths, planting spots and hill fronts, with a probe walking the paths.

## Art

Cozy pixel art on one 48-color palette, drawn at 176 × 264 and shown at a whole-number scale with no smoothing. The jar fills most of the screen; drag sideways to see its edges. See `art/README.md`.
