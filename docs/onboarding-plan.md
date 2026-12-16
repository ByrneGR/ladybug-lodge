# Getting a home ready

*Built (2026-12-15). Next: play it through in a fresh build (`/fresh-sim`) and tune the waits.*

A new player's first minutes are getting a little home ready for their first baby bug. The jar opens bare, with just the egg on the moss ("An egg! Let's get its home ready"). The egg incubates, snug in its shell, while the player plants, waters, tidies and builds. Once the home is ready, it stirs and wants warming.

## The steps

The first six milestones (`Milestone`, in order). Each is crossed off by what the game already reports, so one done early comes up already crossed off.

| # | Milestone | Hint | Done when | Dew |
|---|---|---|---|---|
| 1 | Warm your egg | Hold a finger on the egg | its first warming is done | 5 |
| 2 | Plant something for your egg | Tap Plant and pick a seed | a seed is tucked in | 5 |
| 3 | Wake the seed | Tap Water, then the seed | a plant is watered (the seed sprouts) | 5 |
| 4 | Tidy up the moss | Rake the leaves into a pile, then fling it | a pile is swept off | 10 |
| 5 | Hatch and name your baby | Keep it warm till it hatches | the egg hatches (the name sheet follows) | 10 |
| 6 | Feed your bug nectar | Tap Feed, then your bug | a baby is fed | 3 |
| 7 | Build a trampoline | Something to play on · Tap Plant | a trampoline is placed (the ants come) | 5 |

Then feeding, growing a plant up, misting, nectar, growing the bug up, painting and trimming, as before.

## What makes it feel like a home, not a checklist

- **A bare jar.** `Garden.starting` has no plants, so everything growing is the player's.
- **A first warming, then the egg waits for its home.** A new egg wants warming at once: it glows in and out in a warm orange (`CritterSprite.wantsWarmth`, `WarmTones.beckon`), shivers and shows its flame bubble whenever it wants warming, and the jar opens saying "An egg! Hold it to keep it warm". After its first warming it's `incubating` (`TerrariumGame.incubating`) until the jar's `homeReady` (the moss is tidied, `TerrariumGame.mossTidied`: a pile swept off, or a thing placed), or for `EggWarmth.incubateFor` (10 minutes) if it never is. While it's incubating it rocks now and then but doesn't shiver or show its flame, and a tap or a hold says "Snug in its shell · Get its home ready". When it stirs (`onEggStirred`), the screen says "Your egg is stirring! Hold it to warm it". It's warmed while the ants build (about a minute of warming against 1.5 minutes of building), so the baby hatches into a home that's just been finished.
- **A breeze brings the leaves.** A first jar's first drift waits `Litter.firstWait` (20 minutes). When "Tidy up the moss" comes up, the screen calls it in (`TerrariumGame.breezeSoon`, `Litter.driftBy`): a few seconds later the leaves fall in through the window on a gust that rustles the moss, and the hint says "A breeze blew some leaves in". Every drift now rides in on a gust, so it's how leaves always arrive, not tutorial clutter.
- **Tools come up as they're needed.** A first jar's bar has Plant alone (`Settings.toolsShown`). Each tool joins it, popping in with a click, the first time it has something to do: Water once something's planted, the Rake once leaves land, Feed and Paint once a bug's hatched, the Mist once a plant's grown, the Shears once one's overgrown, Move once two have sprouted. A save from before shows every tool.
- **The shop opens up too.** Its Things show from the trampoline's step on, its Eggs once the first egg has hatched.
- **The trampoline is earned.** It costs 20 dewdrops. The first four steps pay 25, so whichever seed the player buys first (the fern takes all 20 starting dew), the trampoline is affordable when its step comes up, before counting the trickle or what care pays (a test checks this).

## Timing

The fern's stages take 1, 2, 3 and 4 minutes, one watering each; the fittonia's 1, 2 and 4. Roughly: planting and sowing take the first minute, the sprout's first stage runs while the leaves blow in and get raked, it's thirsty again as the trampoline's bought, and the egg is warmed while the ants build. The baby hatches hungry, the Feed button pops up, and the trampoline is ready by the time it's had its first sip.
