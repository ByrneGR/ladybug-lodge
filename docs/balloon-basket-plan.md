# The balloon basket

A target for the raked pile's fling out the window. Once the whole litter's
in one glowing pile, ready to fling (**Raking**), a little hot-air balloon
rises into the window's view from behind the sill and sways back and forth
across it on the breeze. Fling the pile out the window into its wicker
basket and it's a bullseye: dewdrops and exp on top of the rake's own pay.
A miss is just the fling as it always was: the leaves sail off over the
town, and the balloon sinks away. Nothing is lost.

## Why a balloon

It's a thing, not a creature (nothing gets hit), it reads at the view's
distance, and a basket is plainly a place leaves go. The rose and cream
gores echo the planter and the mushroom.

## How it plays

- **Arriving.** The pile turns gold (`TerrariumGame._wholePile`): the
  balloon (`BalloonBasket`, `lib/scene/layers/balloon_basket.dart`, at
  `Depth.birds`, clipped to the window's opening) rises up from below the
  sill over `riseTime`, easing in, and settles to sway across the opening
  (`swayReach` either side of the window's middle, a slow `swayEvery`, a
  bob of a pixel or two), so it's a target that moves but slowly enough to
  lead. Its basket hangs `mouthAbove` the sill, where leaves flung up are
  still about half size.
- **Leaving.** If the pile comes apart before it's flung, the balloon sinks
  back down. Flung and missed, it waits for the leaves to sail off, then
  sinks away.
- **Catching.** A piece out the window (`DebrisSprite._stepOutside`) that
  comes within `pullReach` of the basket's mouth is drawn in toward it,
  more the nearer it is, so a near miss still lands; within `catchReach`
  it drops in and is gone (`BalloonBasket.take`). The first piece in is the
  hit (`TerrariumGame.onBasketHit`); each after it bumps the basket too.
- **The hit.** The basket dips and springs back, the burner flares a warm
  gold flame, a ring of cream and gold sparkles bursts round the basket,
  the view thumps, critters near the pile cheer. It pays
  `Earning.basket` (3 dewdrops, on top of `Earning.raked`) and
  `BalloonBasket.exp` (2) toward the caretaker level
  (`Milestones.gained`), which the level badge sweeps on, and the screen
  gives a heavy haptic and "Right in the basket!". Then the balloon lifts
  off up out of the top of the window, its burner flaring.
- **Reduce Motion.** A swept pile is just gone with Reduce Motion, so no
  balloon comes.

## Later

- Its art drawn by the pipeline from data, like the other sprites, rather
  than in Dart.
- A day-by-day look (its burner glowing at night).
- A streak: hits in a row could pay a little more.
