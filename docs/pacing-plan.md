# Pacing: a first session, a return, a daily ritual

Hypotheses, not data. The goal is a player who opens the jar two or three
times a day for a few minutes, for months. Until now everything was tuned so
one sitting saw it all (plants grown in minutes, the baby grown up in six
minutes fed, the grown ladybug flying within half an hour). That's good for
testing and bad for coming back: the best moment (first flight) was spent on
day 0, and day 1 had nothing new.

## The three goals

1. **The first session is 10 to 15 minutes, with three big moments, and ends
   on a cliffhanger.** The egg hatches and is named; the first plant grows all
   the way up and the baby eats it; a game of ball. It ends with something
   plainly unfinished that resolves in hours: the baby's next meals, a fern
   growing overnight.
2. **Every return pays off within seconds.** Something changed while away and
   something good is waiting: the baby glowing ready to grow up, the fern a
   stage taller, leaves to rake. (Greetings and the welcome-back card already
   do the telling.)
3. **A daily ritual of a few minutes, two or three times a day.** After day 0
   the care timers run in hours, not minutes: each visit has a few small jobs
   (water what's nibbled or growing, rake the drift, mist, trim) and play
   fills a stat about once a visit.

## The timeline it aims for

| When | What happens |
|---|---|
| Session 1 (10–15 min) | Letter, egg warmed, fittonia sown and grown (about 5 min of growth), rake, hatch and name, first meal, a ball game (Happy 2), the fern sown |
| Hours later (day 0 / day 1) | The baby's had its three meals (80 min each, eaten while away) and glows ready: grow up. The fern's grown a stage a watering |
| Day 1 | The fern grown all the way up (four waterings over about 7 hours of wet soil), the first misting, the trampoline, the first trim |
| Days 1–2 | The adolescent needs a nap (Cozy 2): the bed |
| Days 2–3 | The adolescent's two meals (8 h each) done: grown, first flight |

## The levers

**Kept fast (session 1):** the egg (incubate, three warmings 20 s apart), the
fittonia's growth (1, 1, 2 minutes a stage: the egg's food has to be ready the
first time), the first drift (called in by the tidy step), the ball, the
milestone order up to `regrow`.

**Slowed to hours:**

| Lever | Was | Now | Why |
|---|---|---|---|
| Baby `growHours` (3 meals) | 0.1 (6 min) | 4 (80 min a meal) | Grows up on the first return |
| Baby `needs` | Happy 3 | Happy 2 | One ball game in session 1 meets it, so the return is the payoff, not a chore |
| Adolescent `growHours` (2 meals) | 0.075 (4½ min) | 16 (8 h a meal) | Grown on day 2 or 3 |
| Adolescent `needs` | none | Cozy 2 | A nap in its own bed: the bed's reason, day 1–2 |
| Fern stages | 1, 2, 3, 4 min | 15 min, 1 h, 2 h, 4 h | The overnight plant; grown on day 1, a reason to water each visit |
| Fittonia `regrowHours` | 2 min | 1 h | A nibbled plant wants water once a visit, not every two minutes |
| Overgrowth `tidyMinutes` | fittonia 12, fern 15 | 360, 480 | First trim on day 1, then once a day |
| Litter `every` | 3–6 min | 45–90 min | A drift to rake each visit, not every few minutes |
| Ball `rest` (a block of Happy) | 45 s | 20 min | Play fills a stat once a visit |
| Hide and seek `rest` | 2 min | 30 min | The same |
| Trampoline `restMinutes` | 2 | 60 | The same |
| Bed `restMinutes` (between naps) | 3 | 120 | A nap a visit or two |
| Boombox `restMinutes` | 3 | 60 | The same |

**Currency.** Session 1 used to end with about 85 dew and nothing left to
want, so day 1 bought everything at once. Things now cost a day or so of care
to save for: trampoline 20 → 30, bed 25 → 40, boombox 30 → 50. Seeds and the
ball are unchanged (session 1 buys them).

**Milestones.** Same acts, one move: `mist` comes straight after `growUp`, so
the first daily misting is part of day 1 rather than days 2–3. While the
baby grows, session 1 ends on the caught-up message, not a quest to wait on.

**Long waits.** When the quest on show can only move on with time (5
minutes or more) and nothing needs the player, the pill says "All caught up
for now · Your jar keeps growing while you're away", and a tap says plants
and bugs take their time, keep growing while they're away, and to check
back in a little while (or later today, or tomorrow). No hour counts: it should feel relaxed, not
like a timer (`LongWait`). Session 1's growUp is the first. Growing up
(growUp, fly) shows as a quest only once the bug's ready to tap, or short of a
stat; while it grows, one that can be done now steps in.

## Not yet

- A gentle opt-in notification when something good is waiting ("Dotty is
  ready to grow up!"): the strongest return lever, needs a notifications
  plugin.
- New bug kinds and Scout's later eggs (goal 4, the week-long arc).
- Measuring any of it: session length, D1/D7, how many players rename their
  bug.
- The debug clock and play speed still skip it all for testing.
