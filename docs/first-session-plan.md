# The first ten minutes

*Since (2026-12-15): the jar opens bare and the egg incubates while its home is got ready (`docs/onboarding-plan.md`), so the timeline below is history.*

*Since (2026-12-13): every stage is minutes (fern 1, 2, 3 and 4 min, grown in 10; fittonia 1, 2 and 4 min, grown in 7), so a plant is grown within minutes of planting and the ladybug grazes the fern as well as the fittonia. The tables below are the first pass.*

*Built: the numbers, waterings per stage, one-second grow checks, the first day's litter, the nudge and the away hint. Next: play it through in a fresh build and tune.*

A new player should get ten minutes of play with never more than a few seconds of nothing to do, then a gentle hand-off to the idle game ("it grows while you're away"). This plan does that with the systems we already have. It tunes their numbers and adds two small pieces: a stage can name its own number of waterings, and the tool that has work waiting pulses.

## The idea: spin plates

The moment-to-moment fun is keeping a few things going at once: the fern wants water, the egg is ready, the baby is hungry, the new seed wants patting down. Each one needs you for 10 to 40 seconds, then goes quiet for a minute or two while it works. With three or four of them on staggered timers there's always one ready.

So **every plant's first two stages run in minutes, the rest in hours.** It's true of every planting, not just the first session's. Planting something new always gives you a quick little loop (sow, sprout, water, grow, water, grow), and then it settles into the slow, come-back-tomorrow part. That's also how the first session ends on its own: by the ten-minute mark everything has reached an hours-long stage.

All times here are real time at 1× play speed. If we ship a play speed above 1, multiply the data's numbers by it so the real times stay the same.

## The timeline

| Time | What's happening | What the player does |
|---|---|---|
| 0:00 | The jar opens: the fern's curl on dry soil with a drop bobbing over it, an egg rocking on the moss. | **Water the fern** (watering 1 of 2). It glides through its growing frames for a minute. |
| 0:20 | The egg is ready and glows. | **Tap the egg**: it shakes, cracks, and the baby pops out hungry. |
| 0:40 | Hunger bubble over the baby. | **Feed it**: gulp, munch, hearts. It's now fed for hours; it grows up at about 9:00. |
| 1:10 | The fern's soil is dry again. | **Water the fern** (2 of 2). |
| 1:30 | Litter lies on the plots next to the fern. | **Rake** it off the edges ("Cleared for today!"). |
| 2:10 | The fern reaches its fiddlehead: pop, the baby turns to look. | Watch. Then **water** it (fiddlehead watering 1 of 2). |
| 2:30 | The Plant button pulses. | **Plant a fittonia** on the plot just raked: pick it, dig, dig, shake the seed bag, the trowel pats it down. |
| 3:20 | The patted seed glows. | **Water the seed**: the ground swells, cracks, and the sprout bursts up (fittonia watering 1 of 2). |
| 3:30–4:30 | Fern and fittonia come due about a minute apart. | **Water whichever is dry.** |
| 4:30 | A lull: nothing due for ~30 s. The Paint button pulses. | **Paint the fern** a new color, or tap the baby to make it hop. |
| 5:30 | The fittonia reaches its pair of leaves. | **Water it** (pair watering 1 of 2). |
| 6:30 | The fern reaches its crook. Its next watering lasts hours. | **Water the fern**: the card now says "Water again in 4h". The first plant handed off. |
| 7:00 | Optional: the Plant button pulses again (there's a free plot). | **Plant a second fern**, and its fast stages keep the plates spinning to the end. |
| 7:30–8:30 | Fittonia's last fast watering, the second fern's sprout. | **Water.** |
| 9:00 | The baby grows up: pop, then its **first flight**, a tour of the jar ending in a hero landing. | Watch. The session's finale. |
| 9:30 | The fittonia reaches its mound; everything is on hour timers now. | The last waterings. Hint: "They'll keep growing while you're away." |

What fills each minute, so it never stalls: 0–1 egg and baby, 1–2 fern, 1:30–2:30 raking, 2:30–3:30 sowing, 3:30–6:30 two plants on one-minute timers, 4:30 painting in the lull, 7–8:30 the second fern, 9 the flight.

## The numbers

A watering stays wet until its step of the stage is done (the stage's time divided by its waterings), so a stage's time and its number of waterings set the rhythm.

| Plant | Stage | Now | New | Waterings | Each watering lasts |
|---|---|---|---|---|---|
| Fern | curl | 2h | **2 min** | 2 | 1 min |
| | fiddlehead | 4h | **4 min** | 2 | 2 min |
| | crook | 8h | 8h | 2 | 4h |
| | fronds | 10h | 10h | 2 | 5h |
| Fittonia | sprout | 2h | **2 min** | 2 | 1 min |
| | pair | 4h | **4 min** | 2 | 2 min |
| | mound | 8h | 8h | 2 | 4h |

| Critter | Stage | Now | New |
|---|---|---|---|
| Ladybug | egg | 30 s | 30 s (unchanged) |
| | baby | 1h fed | **8 min fed** |

## What has to change

1. **Waterings per stage (code).** Today a stage's waterings are its time divided by the kind's `wetHours`, clamped to 1–5 with at least 2 on the first stage. A 4-minute fiddlehead would get 1. Add an optional `waterings` to each stage in the manifest (`PlantStage`, used by `PlantType.wateringsAt` before the division). With it, `wetHours` matters only for a grown plant's bites growing back.
2. **The stage times (data).** The tables above in `fern.json`, `fittonia.json` and `ladybug.json`. `growHours` already takes fractions (the egg's is 0.0083).
3. **Grow checks every second (code).** The jar checks growth every 5 s (`growCheckEvery`). For one-minute steps, a stage could pop up to 5 s late and a dry plant's drop would show late. Check every second; it's cheap (no relight unless something grew).
4. **The first day's litter where it's wanted (code).** Today's litter is on 1 to 3 random plots. A first jar should have it on the plots beside the fern, so the rake has something to do at 1:30 and the fittonia's plot needs raking first (the existing "Rake it clear first" flow carries you from raking straight back into planting).
5. **The busy tool pulses (code).** When nothing's been tapped for about 6 seconds, the tool with work waiting pulses gently, picked in order: the egg or a hungry bug, then a dry plant, then litter, then a free plot. Not a tutorial: no arrows, no blocking, no text beyond the hints we have. It does nothing when a tool is out, and keeps it to the button (no pulse in the jar) with Reduce Motion.
6. **The closing hint (code).** When every plant is on an hours-long step and no critter needs anything, a hint once: "They'll keep growing while you're away." Only once per jar.

Everything else in the timeline (sowing, the sprout burst, feeding, raking, painting, the first flight) is built already.

## Things to decide

- **Every baby grows up in 8 minutes**, not just the first. It's in the same spirit as fast early stages for every plant, but a grown ladybug is the big reward. Alternatively, only a jar's first critter grows fast.
- **The play speed after this.** With the early stages fast in the data, the play speed only matters for the hours-long stages. Worth retesting 2×–4× once this is in, to see whether a later session still wants it.
- **Dew.** The first dewdrops would fit naturally here (for a stage reached, a bug fed) once dew exists, as a reason to keep going in later sessions.

## Testing

Tests can't play ten minutes in 20 seconds. Instead they'll check the pieces: the new watering counts and timings per stage, the first jar's litter plots, the pulse's order and its quiet with a tool out, and the closing hint showing once. The whole timeline gets played by hand in a fresh Mac build (`/fresh-mac`).
