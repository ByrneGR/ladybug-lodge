# The opening cinematic, in the game

The mockup (`docs/opening-cinematic/`) is a web page. This is how to make it
the first thing a new player sees: a short story told in a dialogue box over
pixel scenes, which hands off to the jar with the first egg sitting on the
moss, ready to warm.

## When it plays

- **Once, on a first launch:** when there's no saved `garden` or `nursery`,
  so anyone who already has a jar never sees it. Saved as
  `Settings.introSeen` when it ends or is skipped. A player who closes the
  app partway through sees it again next time.
- **Skippable at any moment:** a Skip button in the top right (the mockup's
  "Skip ▸▸"), which goes straight to the jar with the egg set down.
- **Replay:** a debug button beside the clock, for tuning. A player-facing
  "Watch the opening again" can come later, once there's a settings menu.

## How it's built

Two halves, so the hand-off is seamless:

1. **`IntroScreen`** (`lib/intro/`): a screen of its own before
   `TerrariumScreen`, with a small Flame game (`IntroGame`) drawing the
   scenes away from the jar: the town, the storm, the egg cluster, the gutter,
   the flight and the Lodge's outside.
2. **The last scene happens in the real jar.** The screen opens
   `TerrariumScreen` with `intro: true`, and `TerrariumGame` plays a
   `SkipperVisit` (like `BuildVisit`): Skipper flies in at the window with
   the egg, talks, sets the egg down on its starting node
   (`TerrariumGame.startingCritters`) and flies out. The egg arrives
   (`Nursery.starting`'s `arrivedAt`) as it touches the moss, so its warming
   bubble is the first thing the player sees after. The tool bar, bank and
   milestone card stay hidden until Skipper has gone. No camera tricks: the
   jar the player sees in the cinematic is the jar they play in.

The mockup's iris wipe from the Lodge's window into the planter becomes
the cut from `IntroScreen` to the jar.

## The script is data

`assets/content/intro/opening.json`: a list of beats, so lines can be
edited, cut or reordered without touching code (like every other manifest,
`ContentRegistry` reads it):

- `scene` (which scene to show, and how it comes in: fade or iris),
- `narrate` (centered text on black), `say` (a speaker or none, and a line),
- `choose` (options, each with Skipper's reply),
- `cue` (a named move a scene plays and waits for: "egg blows away",
  "Skipper lands", "Skipper sets the egg down", ...),
- `wait` (seconds).

The lines are the mockup's as cut.

## The dialogue box (`lib/intro/dialogue_box.dart`)

Flutter widgets over the scene, as in the mockup, used by both halves:

- **A box** at the bottom: cream with an ink border and a gold inner line,
  or deep plum for narration, a name tag on its top edge, and the
  speaker's portrait on its left (`PixelSprite`, crisp).
- **Typewriter text:** about 40 letters a second, pausing on commas and full
  stops, with a soft blip every other letter (synthesized by
  `build_sounds.py`, quiet, off with the ringer off like the mister's). A tap
  finishes the line; the next tap moves on. A bouncing arrow shows it's
  waiting. The portrait's mouth moves while the text types.
- **A choice menu** above the box, with a pointer and a selection haptic.
- **A pixel font:** the game bundles none yet. Bundle Pixelify Sans (Open
  Font License) as an asset, for the box, the menu and the title.
- Text is set with `textScaler` honored, the box growing to fit, and read
  out by screen readers a line at a time.

## Scenes and their art

Composed for a phone held upright, not the mockup's 3:2 screen, and on the
game's grain (`PixelFit`, coarse pixels for what isn't fine yet). Every
color on the palette.

| Scene | Reuses | New |
| --- | --- | --- |
| The town | `window_view.png`, the jar's window painting, panned sideways across | Birds and the lighthouse blink from `BirdLayer` and `LighthouseLamp` |
| The storm | The same view | A night `Lighting` (dark grade), a rain layer, lightning (`thump`), the lighthouse beam |
| The egg cluster | The egg's sheet and its wobble frames | `draw_egg_clutch.py`: a branch with a broad leaf in the storm |
| The gutter | The egg | `draw_gutter.py`: roof tiles, the gutter and its puddle, storm and dawn colors (a palette swap) |
| The flight | The town view | Speed lines |
| The Lodge | None | Its outside: the biggest art job (below) |
| Your window | The jar itself | Skipper as a visitor |

- **Skipper** (`art/source/draw_skipper.py`, `assets/content/visitors/skipper.json`):
  a maroon ant with a cream face, a blue mail cap and a satchel, riding a
  teal dragonfly. Drawn like the carpenter ants (outlined shapes, domes lit
  from the upper left, `EYES_*` faces), with frames for flying (the
  dragonfly's four wing beats), carrying the egg, landing and talking,
  facing either way, with its maps built by `build_visitors.py`. Its portrait
  (`skipper_portrait.png`, two frames: mouth shut and open) is drawn by the
  same script.
- **The Lodge's outside**, a cottage on the hill above the harbor, its big
  arched window glowing with the planter inside, a chimney, and the "Ladybug
  Lodge · Insect Rescue Center" sign. To sit beside the town view, it should
  be painted like it: a painting (`art/source/lodge/`) snapped to the grid
  and palette by a `build_lodge.py`, as `build_planter.py` does the
  planter. The mockup's drawing is only a placeholder.

## Feel

- Scene changes fade or iris; each scene holds a beat before its first line.
- Haptics: a heavy one on the lightning, a light one as Skipper lands and as
  the egg touches the moss.
- **Reduce Motion:** no lightning flash or shake, the rain hangs still,
  the egg doesn't tumble (it's just gone), fades instead of iris wipes, and
  Skipper glides without bobbing. The text still types.

## Tests

- The script reads and every `cue` names a move a scene has; every line fits
  the box on the smallest phone.
- It plays on a first launch and not with a saved garden or nursery; Skip
  and the end both save `introSeen`; a jar opened after it has its egg on
  the starting node.
- In the jar, `SkipperVisit` sets the egg down where the starting critter
  stands, and the tool bar is hidden until it's gone.
- With Reduce Motion it plays through with nothing tumbling or flashing.

## Skipper keeps coming

Eggs are never bought: every egg after the first comes the same way, Skipper
bringing one in at random times through the game, found somewhere in town
after wind or rain. So `SkipperVisit` is built to be reused: the opening is
its first, longest visit, and later ones are short (fly in, a line or two
about where it was found, set it down, fly off). The game still sells the
ladybug's egg in the shop (`TerrariumGame.buyEgg`, its manifest's `price`);
taking it out of the shop and adding the random deliveries is a plan of its
own, after this one.

## Order of work

**Done so far (a first pass):** the mockup ported to the app as it stands
(`lib/intro/`, see CLAUDE.md's **The opening**): every scene, Skipper and
the box drawn as in the mockup, `introSeen`, Skip, the hand-off to the jar
and a replay button. Its lines are `OpeningLines`, not yet a JSON script;
no sounds or pixel font; the last scene is a picture of the planter, not
the jar itself. The steps below still stand, each replacing its
placeholder.

1. The dialogue box, the script as data, `introSeen`, Skip and a black
   placeholder for every scene, so the whole thing plays from day one.
2. Skipper's art and `SkipperVisit` in the jar: the hand-off.
3. The town, storm, gutter and flight.
4. The egg cluster.
5. The Lodge's outside (the painting first).
6. Sounds and haptics.

## Open questions

- **The game's name:** the app is still titled "Little Critters"; the
  cinematic's title card says "Ladybug Lodge · Insect Rescue Center".
- **Does the choice matter?** Both answers lead to the same place now. It
  could set nothing, or say something small about the keeper later.
