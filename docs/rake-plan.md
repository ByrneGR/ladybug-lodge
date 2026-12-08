# The rake

One tool, one meaning: the rake sweeps debris off the moss. What that does
follows from the debris being gone.

- **Clearing a plot to plant.** Every empty plot lies under a little leaf
  litter. Raking its patch bare clears it: it can be planted. If nothing is
  planted there within `clearHold` (30 s), its litter creeps back and it must
  be raked again, so the player can change their mind and clearing is a step
  of planting, not a chore done ahead. The clock doesn't run while the seed
  tray is open. Clears aren't saved: after a reload every empty plot is
  covered. A plot with a plant on it is never covered.
- **Overgrowth.** Plants shed debris onto the open moss over time,
  saved, capped, never harmful, waiting to be raked: a plant past its first
  stage drops a piece (its kind's `sheds`) about every 3 hours, in front of
  it and off every plot, at most 2 a plant and 10 in the jar; a shedding
  with no room is skipped, not kept.

## Feel (ideas from v1's rake, not its code)

A pull rake lying flat: the finger holds the handle, the head trails behind,
tines toward the finger. It pulls sideways only; moving up or down carries it
to another row. The head carries debris in front of it and passes over what's
behind. Debris pulled past the moss's side is swept off with a puff. Letting go
mid-pull flicks what it holds on; a hard flick launches it off the side. Tines
comb furrows that fluff back up; the pile drags behind more the more it holds;
haptic ticks come closer as the load grows; moss flecks kick up; it hops as it
turns. With Reduce Motion only the furrows show.

## Phases

1. **Rules (no art).** `Debris` and the moss's edges (`lib/world/debris.dart`),
   `Litter` (`lib/world/litter.dart`: each empty plot's litter, seeded from its
   id, and `PlotClearing`'s 30 s clears, paused while the seed tray is open),
   `MossBed.whyNot` saying "Rake it clear first" for a covered plot.
2. **Debris art.** (Done.) Leaf, twig and dried-frond sprites on the palette, drawn from
   data, through the pipeline with their maps; a manifest per kind; one
   `SpriteBatch`, sorted by row.
3. **The rake tool.** (Done; the pile's drag and the hard-flick launch moved
   to phase 4.) `JarTool.rake` and its icon; a pan rakes while it's out;
   the rake drawn crisp at the finger; head and push, sweep-off, flick and
   launch, pile drag, haptics. Dimmed with nothing to rake.
4. **Feel.** (Done.) Furrows and the debris's shadows drawn into the art's
   contact shadows (`GroundMark`s, like critter shadows); the pile drags
   behind as it's pulled; moss flecks; the turn hop; a hard flick launches
   the heap off the side in an arc, with a heavy thump. With Reduce Motion
   only the furrows and shadows: no flecks, hop, drag or launch (it slides).
5. **Planting with the rake.** (Done.) The guide shows covered plots with their litter;
   tapping one while planting says "Rake it clear first" and takes the rake out
   on it; once it's clear the rake hands back to planting with the plot picked.
   A clear plot's rim pulses faintly as its time runs low; critters nearby turn
   to look when one clears.
6. **Overgrowth.** (Done.) Plants shed debris on a seeded clock, caught up at load for
   time away and capped, so a long absence never means a mess. Saved under the
   garden.

Defaults until decided otherwise: every empty plot starts covered; critters
just turn to look at raking.
