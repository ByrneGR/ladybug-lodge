# The ball: a rally

The ball was a flick across the moss that a bug walked after along the paths. The ball could go where the paths don't, so the bug was slow to get there, often gave up, and nudged it from too far off. Now it's a game of catch with a magic ball, and everything it does lands on the paths.

## First pass: you and the bug

1. **Tap the ball** where it lies. It glows, pops up and arcs over to a spot by a path node within reach of the nearest bug that can play (not flying, eating, bouncing or busy). In the air it can sail over a wall.
2. **The bug scampers over** (quicker than its walk), stands on that node facing the ball and heads it with a hop (`Cheer`). Its touch fills the ball with magic: sparkles, and it rises.
3. **It floats** up to hang over another path node nearby, bobbing and drifting a pixel or two, glowing.
4. **It blinks**, slowly and then quicker, with a light tick each blink near the end.
5. **Tap it in time**: a sparkle pop and it shoots to a new spot by the bug. **Miss**: the magic goes out, it drops, bounces twice and lies there, an ordinary ball. The bug watches it fall. It always lands over a path node, so the bug can reach it later.

Each return counts: `BallGame.returns` (3) of them fill a block of Happy, if the bug's rested and not full. A tired or full bug still plays; it just earns nothing. Missing only ends the rally. A tap while it's in flight or dropping does nothing.

With Reduce Motion: no bob, drift or hop; instead of blinking, a ring of pixels round it goes out one by one.

## The power hold

Hold a finger on the ball and pull back to charge and aim the throw (the further the pull the harder, aimed the other way; `docs/features/food-loop.md`); let go to throw it. As it's pulled its halo fills clockwise from the top as a power meter, cream through gold and orange to deep red, the ball turns redder, trembles harder and draws sparks in, and the haptic ticks come closer together. Full, the ring flashes and a second ring pulses round it. Let go: it bursts off with sparks, as far as the power says (30 to 170 pixels, any way), higher and quicker the harder, trailing red sparks. A floating ball held hangs still and keeps its magic. A quick tap is the gentlest throw.

## Later

- The bug plays by itself when nobody's throwing: dribbling it along the paths, now and then popping it up to float and blink as an invitation.
- A blink time that shrinks a little over a long rally, down to about 2 s.
- A kick pose for the grown bug; the baby's nose-bump.
- Sounds: a chime as it lifts, a fizzle as the magic goes out.
- A line from Scout: the ball was her gift.
