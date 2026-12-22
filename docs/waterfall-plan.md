# The waterfall

A fourth thing for the shop: a little waterfall spilling over one of the
planter's pebble walls into a pool on the terrace below. Three goals:

1. **It looks natural in the planter as it is now**: made of the walls' own
   pebbles and moss, in the window's sea blues, as if it had always been there.
2. **It's soothing**: always moving, never busy. Soft water sound, slow
   sparkle, mist, a pool you can trail a finger through.
3. **The bugs play in it**: wading and splashing, floating on a leaf, standing
   under the falls, and sliding down it like a waterslide.

## Where it goes: against a wall, only

The terraces are the planter's best feature, and a waterfall belongs where
the ground drops. So the waterfall stands **against a terrace wall**: its
back rocks bed into the wall's pebbles, as if the water came out of the
terrace above, and its pool lies on the terrace below. (The mockup showed it
looks fine out on the open moss too; against a wall was picked.)

- **Three wall spots**, set in the map, not any plot: `WATERFALL_SPOTS` in
  `build_planter.py`, generated into `planterMap` as `WallSpot`s (an id, the
  wall, its middle across, and the one plot it takes). Each is the back-row
  plot right under a wall that the waterfall (130 wide, below) fits on without
  touching a stair or the planter's sides:
  - **`r5c2`** and **`r5c3`**, the front terrace under the lower wall (its
    base at 429; the stair is at x 20 to 67, so `r5c1` is out).
  - **`r3c2`**, the middle terrace under the upper wall (its base at 297; the
    stair is at x 282 to 328 and `r3c1` would cross the planter's side).
    (`r3c3` clears the stair by 3 pixels: check it in the art and add it
    if it reads right.)
- **It takes just its own plot.** At 130 wide its rim stops about 12 pixels
  short of the plots either side, so they stay free (at 150 it would take
  three a spot). A fern beside it overlaps its rim a little, as ferns
  overlap each other now.
- **Placing it**: the `PlantingGuide` shows only the free wall spots whose
  terraces are open (`ThingKind.againstWall`, the manifest's flag; the other
  plots dimmed as a closed terrace's are). It's saved on its plot, as things
  are (`Thing`), so moving and loading work as now; Move offers only the
  other wall spots.
- **Both terraces it joins must be open**: under the lower wall that's level
  3, under the upper one level 4. Before level 3 the shop says "Opens at
  Lv 3", like `moreRoomLater`. So it's a mid-game thing, after the trampoline
  and bed.
- **One to a jar** at first.

## How it looks

From a painting (`art/source/waterfall/painting.webp`), as the planter was:
a round pool rimmed with tan and gray pebbles, mossy boulders behind it with
a fern, and the water coming down between them in two short steps over a wet
ledge stone, landing in white foam. Phase 1's mockup
(`art/studies/waterfall/mock_painting.py`) showed it at game scale: shrunk to
**130 × 76**, each pixel snapped to the palette, its pebbles match the
wall's, its moss the terraces' and its water the window's sea.

A new `art/pipeline/build_waterfall.py` (in `build_all.py`'s things group)
makes it from the painting:

- **Cut and shrink**: the magenta keyed out, box-averaged to 130 wide (alpha
  weighted, so no fringe), pixels half covered or more kept, snapped to the
  palette.
- **Its masks**, from its colors and kept as a parts map (`build_things.py`'s
  way): the falls, the pool, the foam, the rocks, the front rim.
- **Its frames**, as a thing's are (`frames` side by side):
  - `flow0` to `flow5`: streaks running down the falls 2 rows a frame, each
    pixel of the falls stepping up the falls' own colors in a scrolling
    pattern, so the painted steps hold still and the water moves over them;
    the foam at the foot reshuffled. About 8 a second. (The mockup tried
    scrolling whole columns: it wobbled the steps' shapes.)
  - `still`: the painting as it is, for Reduce Motion.
  - `build0` to `build2`: a pile of the rocks; the pool's rim ringed in, dry;
    the boulders up, the falls dry. Painted over the painting's pixels by
    the script (the water's pixels become the dry stone and earth under it).
- **Its maps**: normal and occlusion like every thing, so the light shader
  lights it, and the water a touch glossier.

**In two layers, so bugs can be in it**, as the bed draws its covers over a
bug (`BedCovers`):

| Layer | Holds | Sorts at |
| --- | --- | --- |
| `back` | the boulders, the falls, the pool and its back rim | the wall's `baseY`, so it covers the wall and a bug on the terrace above is behind it |
| `rim` | the pool's front rim stones | the thing's foot, in front of a bug in the pool |

A bug in the pool sorts between them and is **sunk and cut at the water's
surface**, as a bug's head is cut at its chin in bed
(`CritterSprite.headPart`): drawn some rows lower than its feet, and only
what's above the surface row shows, with a ripple ring round it. The mockup
showed this reads as wading with no new art.

**On top of the lit art**, drawn in palette colors on whole pixels like the
other effects:

- `WaterfallSparkle` (`lib/scene/waterfall_fx.dart`): a few slow glints on
  the pool that fade in and out (cream, `screen`), ripple rings spreading from
  the foot of the fall every couple of seconds, and drifting mist motes. A few
  drops leap off the ledge stone between the two steps.
- **A rainbow** in the mist on sunny days (`window_days.dart`'s day), very
  faint, only when the light's from the window. Small and rare enough to be a
  nice find.
- **Caustics**: a soft shimmer of light from the pool on the boulders behind it
  (`screen`, smooth, allowed for soft light). At night the candle glints in it.

The look gets a mockup first (phase 1): the waterfall pasted into a
screenshot of the planter at game scale, under each wall, by day and night,
next to a fern, the trampoline and a grown ladybug for size.

## How it sounds

A soft loop, `assets/sounds/waterfall.wav`, from `build_sounds.py`'s own parts
(`band`, `mist`, `drop`): low filtered noise for the fall with a slow swell,
and now and then a gentle plink. It plays while the jar's open and the
waterfall's built, quietly, ducks under a CD song, and is silent with the
ringer off, as songs are. A splash, a slide's whoosh and a plunk get short
sounds of their own.

## Building it

Built by Randy and Chip like the trampoline (`buildMinutes`, `build0` to
`build2`, their `work` loops; no build story at first, so they work their
loops as the bed's builders do). Built, the payoff is the water arriving:

- **The first flow**: a trickle starts between the top boulders, runs down
  the dry steps, then the falls gush on, the pool fills from the middle out in
  a couple of seconds, the first ripple ring spreads and the sound fades in. Bugs nearby
  look. "Waterfall's flowing!" (`onThingBuilt`). At once with Reduce Motion.

## The bugs and the water

The waterfall fills **Cozy** (a soak is soothing; the trampoline fills Happy,
the boombox Friends, the bed Cozy, so it gives a second way to Cozy that
doesn't need a nap). A bug that's out of its egg, fed, rested since its last
go and not full in Cozy goes for a go at a grow check, one at a time, as
`_sendJumpers` sends jumpers. A go is one of these, by its stage:

- **A bath** (every stage): it walks to the pool's edge, wades in to its
  middle (the waterline creeping up it), splashes, ducks under and pops up,
  then climbs out and **shakes off**: a quick squash and stretch, left and
  right, flinging droplets that arc out and land as dark specks on the moss
  that fade. Sparkly and clean for a moment after. The baby only wades and
  splashes at the shallow edge.
- **Floating** (adolescent and grown): it climbs onto a leaf raft (a small
  leaf from the litter's leaf art) and drifts slowly round the pool, turning,
  its eyes half shut. The calmest thing in the game: about 20 s, the raft
  bobbing a pixel on the ripples.
- **Under the falls**: it stands in the splash at the foot with its eyes shut
  and a big smile, water beading off its shell. Short, mostly a fidget
  between the others.
- **The waterslide** (adolescent and grown): it walks to the stairs, climbs to
  the terrace above, walks to the top of the falls and sits on the top step,
  gives a little wiggle, and whooshes down both steps **on its back** (its
  `lying` body under its head, the parts tucking in uses, already drawn for
  every stage), with spray off its sides. Each step is short next to a
  68-pixel ladybug, so it's a quick, bumpy plunge (a bump on the ledge, then
  down), not a long ride: the fun is in the splash. **Splashdown** in
  the pool: a crown of droplets, a ring, a thump, it bobs up laughing, paddles
  to the edge and climbs out to shake off. Then it may go again (up to three
  slides a go), so the stairs finally get used.
- **A grown ladybug flies up** instead of taking the stairs, now and then
  (when it can fly, not with Reduce Motion), and through the mist on the way.

Each is its own `Wander` errand, like `jumpOn` and `danceBy`, with the slide
and float run by a new `lib/world/splash.dart` (`WaterGo`, `WaterPlay`: the
bath, float, shower and slide), worked out from how far into it the bug is,
as `Bounce` is. A go done fills a Cozy block (`Nursling.soaked`, `soakedAt`,
saved; "Dotty is cozier!"), with a `restMinutes` between goes. While the jar
was closed it soaks as the trampoline's goes count (`awayShare`, `awayPerDay`).

**Between goes**, as a habit (`lib/world/idle.dart`): a free bug near the
pool now and then walks to its edge to watch the water, or dips its head to
sip. A bug that's played in it lately sits by it more.

**Two at once**: if two bugs are ready together, the second may join the
first: two floating, one splashing the other, or a slide into a pool where
another bug's floating (it bobs). Later, after one bug plays well.

## The player's part

Tapping is light, as the trampoline's is, and never needed:

- **Cannonball**: tap a sliding bug before it hits the water and it tucks into
  a ball (`spinning`, as the flip does) for a bigger splash: a tall crown of
  water, a wide ring, the nearest bugs cheer, a heavy haptic. Taps change the
  fun, not the Cozy block.
- **Trail a finger through the pool**: with no tool out, a touch or drag on the
  water leaves ripples behind the finger and a soft plink, and a floating bug
  rocks on its raft. A fidget toy for its own sake, and the soothing part you
  can touch.
- **Tap the falls**: the bugs near it look, and it says what it's for
  ("Waterfall · Makes bugs cozier", or "Dotty's next soak in 40m").

## The rest of the game

- **Shop**: under Items, after the bed: Waterfall, price **120** (more than
  the boombox's 50: it's a centerpiece, and it's mid-game). "Makes bugs
  cozier". Reasons it can't be bought: "Opens at Lv 3", "Yours".
- **Bug card**: Cozy's note says the waterfall too ("Soaks again in 1h",
  "Ready for a soak"), and Get one in the card opens the shop on it.
- **Move**: it moves like any thing, but only to another free wall spot.
- **Terrain**: the pool's ground isn't paintable (its tiles are left as they
  are), and grass doesn't grow in it.
- **Litter**: debris never drifts into the pool; a leaf that would floats on
  it instead and drifts to the edge (later, if it's nice).
- **Hide and seek**: behind the fall is a hiding spot (`hiding_spots.dart`).
- **Quests**: after it's in, run `/quest-audit` for one ("Watch a bug ride the
  waterslide").
- **Plants**: it does **not** water the plots by it, so watering keeps paying
  its dewdrops. (Tempting, but it'd undercut the watering loop.)

## Reduce Motion

The water shows `still`; no glints, mist, ripples, rainbow or caustic shimmer
moves. Bugs only bathe at the edge with faces (no wading under, ducking,
shaking, floating or sliding). The finger leaves no ripples. The sound plays.

## Phases

Each phase is a commit, with its tests, its feature doc updated (`things.md`)
and `flutter analyze` and `dart tool/test.dart` passing.

1. **Mockup.** (Done: `art/studies/waterfall/mock_painting.py`, from the
   painting; a hand-drawn try, `mock_waterfall.py`, looked rough and was
   dropped.) Against the lower wall and on the open moss, at 110, 130 and 150
   wide, with ladybugs for size and a flow GIF. Picked: the painting, against
   a wall, 130 wide.
2. **The thing.** (Done: see **The waterfall** in
   `docs/features/things.md`. Bugs don't want or play in it yet,
   `ThingKind.playable` false, till phase 4; it sorts by its foot as one
   layer, as nothing goes in the pool yet, and the rim's own layer comes
   with phase 4.) Its manifest (`assets/content/things/waterfall.json`),
   `build_waterfall.py` and its maps, the wall spots in the map,
   `againstWall` placement, the two layers' sorting, the flow loop, the shop
   entry, building and the first flow. Tests: only free wall spots take it,
   both terraces must be open, it takes just its plot, it saves and loads,
   sorting puts a bug in the pool between `back` and `rim`.
3. **The look's extras and sound.** Glints, ripples, mist, caustics, the
   rainbow; the sound loop and its ducking.
4. **The bath and shower.** The waterline cut, wading, splashing, ducking,
   shaking off, the Cozy block and away time, the bug card's notes. Tests: a
   ready bug goes, the block fills once, rest holds the next.
5. **The waterslide.** The route up the stairs to the top of the falls, the slide on its
   `lying` frame, splashdown, the cannonball tap. Tests: the route is walkable
   from every node, a tapped slide cannonballs.
6. **Floating and the finger in the water.** The leaf raft, finger ripples,
   the sip-and-watch habit.
7. **Feel pass on device**, then hide and seek's spot and the quest.

## Not now

- A second waterfall, or one out on the open moss.
- The waterfall watering plants by it.
- Fish, frogs or lily pads in the pool.
- Kinds other than the ladybug (they'll need their own swimming and sliding
  frames when they come).
