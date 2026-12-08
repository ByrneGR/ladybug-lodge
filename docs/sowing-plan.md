# Sowing: dig, drop, pat, water

Today: rake a plot clear, pick a plant, tap a plot twice and a sprout is
just there, then water it. Sowing puts a short ritual between the pick and
the sprout, so planting feels like planting, and makes watering what wakes
the seed.

## The run

One tool, one place, no switching: the plot knows its step and whatever
the finger does there does that step. Every step is a tap (a drag may come
later, never required). The tool turns over by itself in the beat between
steps.

1. **Dig** (`Sowing.digs`, 3 taps). The trowel, point down, drives in and
   back; a clump of soil arcs out onto a mound beside the hole, and the
   hole steps a shade deeper each tap. Light haptic per tap; the last one
   rests the trowel with a dust puff and a medium haptic.
2. **Sow** (1 tap). A little seed bag over the hole tips and shakes, and the
   one seed tumbles out into the hole and bounces once; the bag floats away
   and the seed sits there visible for a beat. Selection click.
3. **Pat** (`Sowing.pats`, 1 tap). The trowel flips to its flat back; the
   tap pushes the mound into the hole and pats it, squashing a row and a
   ring of crumbs. The pat leaves the ordinary soil patch with a seed
   packet on a twig standing in it (so it's plain what's planted where).
   Medium haptic.
4. **Water.** The can comes out by itself ("Water it to wake the seed"). A
   watering sprouts it: its first stage pops up and its first watering
   starts. Put the can away and the seed just waits: no failure, ever.

Leaving mid-run keeps the half-dug hole (saved); tapping it again picks up
where it was. With Reduce Motion: haptics and state changes stay, the
flying clumps, bounce, squash and puffs don't.

## Model

- `Plant.sowing`: steps done (0 to `Sowing.total`), or null once sprouted.
  A seed never grows (no watering yet), casts no shadow and isn't drawn;
  its soil patch shows only once patted. `canWater` is true for a patted
  seed; `watered` sprouts it. Saved as `sowing` in the garden.
- `lib/world/sowing.dart`: `Sowing` (the counts, `phaseOf`, the hole's
  depth and mound's size per step) and `SowPhase` (dig, sow, pat, water).
- `TerrariumGame`: `sowing` (the seed being sown), `startSowing`,
  `stopSowing`, `sowTap`/`sowTapAt` (a `SowTap`: dug, holeDug, seeded,
  patted, covered, missed). The planting guide's second tap claims the
  plot (`plantOn(..., sow: true)`) and starts sowing.
- `lib/scene/sowing_sprite.dart`: `SowingSprite`, the hole, mound, seed,
  trowel and flying clumps, then the seed packet, on coarse pixels in
  palette colors, sorted with the plant's soil.

## Steps

1. Model, save and rules (tests).
2. The run in the game and screen: taps, hints, haptics, can at the end.
3. `SowingSprite`: hole, mound, seed, trowel, packet.
4. Juice: clump arcs, bounce, pat squash and crumbs, dust puff; sounds.
5. Later: per-kind digs and seeds (a bulb's deep hole, the mushroom's
   spores), helper critters (an ant digging, the ladybug peering in), and
   a drag-to-pour can.

## Feel (second pass)

Everything changes when the trowel strikes, not on the tap: the ground,
the haptic and the hint. Each dig is a wind-up (a dip, a high swing
overhead, a hang) and a plunge with speed lines; the hole and mound ease
to their new size as the soil lands. Between steps nothing pops: the
trowel arcs to rest as the seed floats down, arcs back over the hole
turning onto its back, and rises away fading at the end; the packet's
twig grows, the packet drops on and sways, and when the seed sprouts it
hops off and fades. The can comes out only once the trowel has gone.
