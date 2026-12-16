# First milestones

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
