# First milestones

*Since (2026-12-20, latest): catchBall and paint moved up to just before grow, so there's something to do while the first fittonia grows instead of sitting on "Grow a plant all the way up". See **The order (2026-12-20, latest)** below.*

*Since (2026-12-20, later): a terrain quest after paint, and the mist and bullseye steps rewritten for misting all the way round and the shooting line. See **The order (2026-12-20, later)** below; it replaces the order after it.*

*Since (2026-12-20): six new quests (the middle terrace, first flight, a header, a bullseye into the balloon, a dance party, Happy filled all the way) and a new order, in acts. See **The order** below; it replaces the order in the notes after this one.*

*Since (2026-12-15): the first six are now getting a home ready for the egg (`docs/onboarding-plan.md`): warm (its first warming), sow, water (which the sprout crosses off too), rake, hatch, feed; then trampoline (moved after feeding; now "See what Dotty wants": open the bug's card to see what it wants, then get it the trampoline), grow, mist, nectar, growUp, paint, trim. The table below is the first pass.*

*Built (2026-12-14): the list, the card, dewdrops and exp, the caretaker level, saving. Next: play it through in a fresh build and tune the rewards and order; give exp other sources (everyday care, as v1's caretaker rank did) once there's something a level unlocks.*

A new player is shown the jar's first steps as milestones, one at a time on a small light pill centered at the top: what to do and a hint how. Doing it crosses it off; tapping the card collects its reward, dewdrops and exp, and the next one comes up. They follow the first session (`docs/first-session-plan.md`) from the egg to the baby growing up and a little past it, so they teach every tool once.

## What v1 did, and what we keep

v1 had two pieces. **Starter quests** (`StarterQuest` in v1's `garden.dart`): the guided first steps, one at a time on a quest card at the top of the jar, each with a coin reward, claimed in the Garden Book, the button it needed glowing. And a **caretaker rank** (`caretaker.dart`): exp for every kind of care, ranks at set totals, each rank-up bringing an egg.

We keep: one step at a time, on a card over the jar; a reward you collect with a tap (it's the moment you cross it off); a step done before it's shown counts, so it comes up already crossed off; titles that name your bug. We change: the reward is collected on the card itself, not in a book (v2's field book is for kinds grown up); exp comes from milestones only for now, and fills a **caretaker level** shown on the card.

## The milestones

In order. Each is done by something the game already reports (`Earning`, or a callback), or, for a save from before milestones, by what's already true in the jar when it opens (`MilestoneJar`).

| # | Milestone | Hint | Done when | Dew | Exp |
|---|---|---|---|---|---|
| 1 | Hatch your egg | Hold a finger on it to warm it | an egg hatches | 5 | 10 |
| 2 | Water your fern | Tap Water, then the fern | a plant is watered | 3 | 10 |
| 3 | Feed Dotty nectar | Tap Feed, then Dotty | a baby is fed | 3 | 10 |
| 4 | Plant a seed | Tap Plant and pick one | a seed is tucked in | 5 | 15 |
| 5 | Wake the seed | Water it to sprout it | a seed sprouts | 5 | 10 |
| 6 | Grow a plant all the way up | Water it each time it's dry | a plant is drawn grown | 10 | 20 |
| 7 | Pick nectar | Tap the gold drop over a grown plant | nectar is picked | 3 | 10 |
| 8 | Sweep up the leaves | Rake them into a pile, then sweep | a pile is swept | 5 | 15 |
| 9 | Get a trampoline | It's free · Tap your dewdrops for the shop | a thing is built | 5 | 15 |
| 10 | Help Dotty grow up | Fed and happy, then tap it | a bug grows up | 15 | 30 |
| 11 | Change a plant's color | Tap Paint, then a plant | a plant is painted | 3 | 10 |
| 12 | Give a plant a trim | Saw across its dotted line | a dried piece is sawn | 5 | 15 |

70 dewdrops and 170 exp in all. The 70 is about one more seed after the first and most of a second egg, on top of what care pays.

## Exp and the caretaker level

`Caretaker.levelOf(exp)`: level 1 at 0, then 20, 50, 90, 140, 200, each gap 10 more than the last. The milestones take a new player to level 5. A level-up says "Caretaker level 3!" with a heavy haptic. Levels unlock nothing yet.

## On screen

`MilestoneCard` (`lib/milestone_card.dart`), a small cream pill centered on the screen under the top row (the bank, the field book), after v1's quest pill, so it never covers the jar; hidden whenever the tool bar is (a card, the shop, the book or the naming sheet open): a checkbox, the title, then the hint and its rewards on one line (a dewdrop and the dew, then the exp), and the level's exp as a hairline along its foot. Done, its box ticks, the title is struck through in pen (`CrossedOutName`), the pill turns a warmer cream with a gold edge and says "Tap to collect"; tapped, the reward floats into the bank (`TerrariumGame.rewardMilestone`, `Earning.milestone`), the exp line fills and the next card pops in. With Reduce Motion no strike or pop: it just changes. Once all are collected the card is gone.

## Saving

The save's `milestones` section: `done` (ids crossed off), `claimed` (ids collected) and `exp`. `fromJson` never throws: an id it doesn't know is dropped. No section reads as a new list; what's already true in the jar is crossed off as it opens, ready to collect.

## The order (2026-12-20, latest)

As below, but the baby's first days are play, power, catchBall, paint, grow, eat, regrow. Playtesting found the player waiting on "grow" with nothing to do: the fittonia's waterings come a stage at a time, and play and power go by quickly. Neither of the two moved needs a grown plant: catching the ball comes straight after the full-power throw, while the ball's still out, and a sprout takes a color (it grows up in it). The Paint tool now comes up earlier, with its quest. Growing up is growUp, trampoline, flip, nap, terrain.

Level 3 (105 exp) now lands with catchBall (110), not grow, so the middle terrace opens a little before its quest; it's still open by then (a test checks). Levels 4 and 5 still land with growUp and fly. Paint's 3 dew now comes before the trampoline, which only adds to its budget.

## The order (2026-12-20, later)

As the order below, with one quest added: **terrain** ("Change the ground", 3 dew, 10 exp), right after paint in Growing up, so the two decorating quests come back to back while the adolescent eats. The Terrain tool comes up once a plant's grown all the way up (long done by then) or at its quest. Crossed off by `trueIn`'s `terrained` (any patch laid that isn't moss, `TerrariumGame.terrainLaid`, so a save from before counts) and at the tap that lays one; it works the same with Reduce Motion (the patch swaps at once).

The extra 10 exp moves level 5 from header to fly (310 exp); levels 3 and 4 still land with grow and growUp. The whole list gives 410 exp, level 5.

Rewritten for features since: **mist**'s steps say to sweep all the way round the plant (each side glows as the mist reaches it); **bullseye**'s say to pull the pile past the dashed shooting line on the front terrace before the balloon comes.

Not given a quest, since: a second CD (a purchase, and nearly the dance again), Chip's drill and the bug lying in bed (nothing to do), the window's days turning every 10 minutes (as before).

## The order (2026-12-20)

The rule: whatever the player is waiting on (a plant growing, a bug fed long enough), the quest on show is something to do meanwhile, and the waited-on thing crosses itself off in the background, so it comes up already done. Toys come up in the gaps; each toy's skill quest follows right on its first use, while it's fresh, except the hardest, saved for later.

| Act | Quests | Why here |
|---|---|---|
| A home for the egg | letter, warm, sow, water, rake, hatch | Unchanged: the onboarding (`docs/onboarding-plan.md`). The egg incubates till the moss is tidied. |
| The baby's first days | play, power, grow, eat, regrow | The fittonia's still growing when the egg hatches (about 7 minutes of wet soil). The ball fills that wait, and a full-power throw follows while the ball's new. By the time "grow" shows it's often done. The hungry baby eats it at once, then a nibbled plant wants water. The caretaker level 3 that opens the middle terrace lands with grow (a test checks). |
| Room to grow | terrace, variety, move | Right after the level up says the middle terrace is open, plant up there. A new kind planted there crosses off both. Then rearrange. |
| Growing up | catchBall, growUp, trampoline, flip, nap, paint | The baby needs Happy 3 and 6 minutes fed. A second game of ball (catching it in the air) is a block of Happy while it eats. Grown up, the adolescent's 4½ minutes fed fill with the trampoline, a flip, a bed and paint. Level 4 lands with growUp. |
| Grown | fly, header, trim, mist, bullseye, dance, seek, happy | Its first flight is the big payoff. A header, the hardest ball skill, now the player throws hard. By now a grown plant has dried out a piece to trim and wants misting. Then the longer games: a bullseye into the balloon (leaves drift in every few minutes, so there's a retry), a dance party (the boombox, 30, saved up for), hide and seek (wants a tended garden and plants to hide behind). Last, Happy filled all five blocks, the long goal that ties the toys together. Level 5 lands with header. |

New quests and how they're crossed off: **terrace** (a plant sown on a plot past the front terrace, `trueIn`'s `upperPlots`), **fly** (a bug grown all the way up), **header** (`onBallTouched` with `BallTouch.header`), **bullseye** (`onBasketHit`; with Reduce Motion, where no balloon comes, any sweep), **dance** (a bug dances a song through, `TerrariumGame.onDanced`), **happy** (a bug's Happy full). The idle nudge's finger taps the ball for each ball quest.

Not given a quest: the field book (it opens by itself on its first page), Scout's eggs (not in the jar yet), the back terrace (one terrace quest is enough), the window's days and welcome back (nothing to do).
