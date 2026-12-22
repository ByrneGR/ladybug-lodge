# The rope basket

A target for the raked pile's fling out the window. Once the whole litter's
in one glowing pile, ready to fling (**Raking**), a wicker leaf basket is
lowered into the window's view on a rope and swings back and forth across
it, as if from a pulley line out of sight above the window. Fling the pile
out the window into it and it's a bullseye: dewdrops and exp on top of the
rake's own pay. A miss is just the fling as it always was: the leaves sail
off over the town, and the basket is hauled back up. Nothing is lost.

## Why a basket on a rope

It started as a little hot-air balloon, but a balloon reads as something
that carries people, and the game is for kids: it felt wrong to fling
things at it. A basket is plainly where leaves go, nothing lives in it,
and hanging on a rope it still has a reason to move, so it stays a target
to lead.

## How it plays

- **Arriving.** The pile turns gold (`TerrariumGame._wholePile`): the
  basket (`RopeBasket`, `lib/scene/layers/rope_basket.dart`, at
  `Depth.birds`, clipped to the window's opening) is lowered from above the
  window over `lowerTime`, easing in, and swings across the opening
  (`swayReach` either side of the window's middle, a slow `swayEvery`, a
  bob of a pixel or two), its rope leaning in toward the middle the further
  it's swung out (`ropeLean`), so it's a target that moves but slowly
  enough to lead. Its mouth hangs `mouthAbove` the sill, where leaves flung
  up are still about half size.
- **Leaving.** If the pile comes apart before it's flung, the basket is
  hauled back up. Flung and missed, it waits for the leaves to sail off,
  then it's hauled up empty.
- **Catching.** The bundle out the window (`PileBundle`) that comes within
  `pullReach` of the mouth is drawn in toward it, more the nearer it is, so
  a near miss still lands; within `catchReach` it drops in whole
  (`RopeBasket.catchBundle`): the hit (`TerrariumGame.onBasketHit`).
- **The hit.** The basket's heaped with leaves, plunges on its rope and
  bounces back, wiggling; the window flashes, rings and sparkles burst,
  fireworks go up round it and confetti rains over the planter, the view
  thumps, critters cheer. It pays `Earning.basket` (on top of
  `Earning.raked`) and `RopeBasket.exp` toward the caretaker level, and the
  screen says "Bullseye!". Then it's hauled up out of the top, full.
- **Levels.** Each hit clears a leaf toss level and the next basket is a
  size smaller (`LeafToss`), and harder to hit; the basket pops down to its
  new size before it's hauled up and the screen stamps on "Leaf toss level
  1 cleared!". A miss never costs a level.
- **Reduce Motion.** A swept pile is just gone with Reduce Motion, so no
  basket comes.

## Later

- Its art drawn by the pipeline from data, like the other sprites, rather
  than in Dart.
- A glimpse of where it goes: a pulley on the tree outside, or the basket
  tipped into a compost heap in the town.
- A streak: hits in a row could pay a little more.
