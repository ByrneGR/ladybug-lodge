# Warming the egg, round two

The first pass works: hold the egg, a ring fills, three fills hatch it. It's
over in about fifteen seconds, there's nothing telling you when to warm it,
and the ring is a sprinkle of dots that's easy to miss on the moss. This
round makes it a little ritual: the egg asks, you warm it, it settles, it
asks again.

## The rhythm

- **Longer holds.** `EggWarmth.holdFor` 4 s → 6 s, so a hold is a moment
  with a heartbeat building under the finger, not a blip.
- **A rest between warmings.** After a warming the egg is toasty for
  `EggWarmth.restFor` (20 s of garden time, so play speed and the debug
  clock shorten it). Held then, the ring and its pips show but don't fill,
  and the note says "Toasty and snug · Warm it again in 12s". The rest is
  saved (`Nursling.warmedAt`), so closing the jar doesn't reset it, and time
  away counts.
- **Three warmings**, as now. All in, about a minute (3 × 6 s held plus
  2 × 20 s resting) instead of fifteen seconds. Every number is one constant.

## The sign it wants warming

When it's had its rest and wants warming (`EggWarmth.wantsWarming`):

- **A bubble with a little flame** over it, the same bubble a hungry baby
  shows its drop in (`HungerBubble.warm`), so "a bubble over a critter" keeps
  meaning "it needs you". It hides while the egg is held.
- **It shivers** now and then (`EggRock.shiver`: a quick, small
  left-right-left-right, every 2 to 4 s), where a toasty or resting egg only
  rocks gently every 6 to 14 s. Not with Reduce Motion (the bubble still
  shows).

A first egg starts wanting warming, so the bubble is there from the start.

## A bolder ring (`WarmRing`, `lib/scene/warm_ring.dart`)

Its own component over the ground band (`Depth.guide`, like the bubble), so
a plant in front can't hide it:

- **A whole ring, not dots:** an unbroken band of coarse pixels round the
  egg, a little wider than the old one, with a fine-pixel ink edge all round
  so it reads on bright moss. Its empty part is pale cream, its lit part
  gold, filling clockwise from the top, with a cream spark at the leading
  edge.
- **It beats:** on each heartbeat it swells a coarse pixel for a moment and
  its gold flashes brighter, so you see the heartbeat you feel.
- **Pips above it**, one per warming: done ones gold, the one being warmed
  blinking, the rest pale, so you know how far along you are.
- **A warming bursts:** the ring flashes cream and rushes outward as it
  fades, and three hearts float up off the egg.
- With Reduce Motion the ring still fills (it's progress), but doesn't
  swell, burst or blink.

## Tests

- `egg_warmth_test.dart`: a resting egg doesn't fill when held, and wants
  warming again once rested; the new hold time.
- `hatching_test.dart`: in the jar, a warming starts the rest, which is
  saved and counted in garden time; the bubble shows while it wants
  warming and not while resting or held; three warmings still hatch it.
- `warm_ring_test.dart`: the ring's cells are unbroken and lit in order as
  it fills.
