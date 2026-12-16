# The food loop

*Decided 2026-12-16. Replaces hand-feeding nectar (`docs/nectar-plan.md`) for now.*

One loop the player can say out loud: **water grows plants, plants feed bugs, fed and happy bugs grow up.**

## Bugs eat plants, every stage

- Every stage out of its egg **grazes** the plants its kind eats (`CritterType.eats`), walking over by itself (`Wander.graze`). Nobody is hand-fed.
- A stage's **meals** (the manifest's `sips`, kept as the field's name) are how many bites it takes to grow up; each bite fills its belly for its **meal time** (`CritterStage.sipTime`: its share of `growHours`). The grown bug, which doesn't grow, is full for `Nursling.biteFill` (4 hours) a bite. One rule.
- A stage that's had all its meals and waits on its stats (Happy) stops eating, so it doesn't strip the plants.
- **Only grown plants feed bugs.** "Grow it all the way" is the goal, and the starter plant is quick.
- **Eaten plants come back with water.** A nibbled plant wants water and grows its bites back while wet (as now).
- Hungry is never bad: a bug with nothing to eat waits, a leaf in its bubble.
- Diet is per kind for now (ladybugs: fittonia and fern at every stage).

## Shelved, not deleted

`Shelf.nectar` (`lib/world/shelf.dart`) shelves nectar, misting and hand-feeding together, the way the mushroom is shelved: the code, art, sounds and tests stay (the tests that cover them turn the shelf off), but in the game:

- plant kinds load without their `nectar`, so nothing is misted, makes nectar or wants water for it;
- the Mist and Feed tools aren't on the tool bar, the bank shows no nectar, and the feed, mist and nectar milestones are left out;
- babies graze.

Misting is worth bringing back later with a job in this loop (e.g. a misted plant grows its bites back faster).

## The starter plant

The fittonia is the first food: cheaper (15) and quicker than the fern.

- Grows in about 4 minutes of wet soil (stages of 1, 1 and 2 minutes; was 1, 2, 4).
- Its bites grow back one per 2 minutes of wet soil (was an hour), so the first session sees the loop; the fern's stay slow.
- 2 bites a side, 4 in all: a baby's 3 meals take 3, so its next meals (and the adolescent's) wait on a watering.

## Scout's letter

The egg comes with a letter from Scout, tied on with twine (`Nursling.letter`). It never says what's inside: the hatch is the reveal.

> Dear keeper,
> This little egg blew out of its clutch in last night's storm. Now it's yours to raise.
> **Keep it warm.** Hold it close now and then, and it'll hatch before long.
> **Bugs grow by eating,** and every kind loves its own food. This one loves **fittonia**. Plant some, and keep it watered!
> — Scout

(The food is its kind's first `eats`.)

- Reading it is the first quest. The egg doesn't ask to be warmed until it's read: one thing to tap at a time.
- A tap on the letter (its own finger-sized box beside the egg) opens it as a paper card with Got it. Closed, it comes off the egg and goes to the yearbook's **Keepsakes** tab (saved in the book's section), filed as "A letter from Scout" until its bug hatches, then "Dotty's letter". Opened from there it has a Get seeds button.
- Before the hatch everything says "your egg": the seed tray tags the fittonia "Your egg's food", the plant quest says "Plant fittonia for your egg". The naming sheet says **It's a ladybug!**

## The ball

The first toy: free, the hatch quest's reward. It lies loose on the moss (no plot, no ants). Flick it with a drag; it rolls, slows, bounces off the moss's edges; a bug that wants playing scampers after it and nudges it back. A game (a few chases) fills a block of Happy; it rests a minute between games. The trampoline stays the bigger Happy toy, bought later.

## The first session

| ~Time | Quest | |
|---|---|---|
| 0:00 | Read Scout's letter | the letter glows, the finger taps it |
| 0:15 | Warm your egg | now the egg glows and hops |
| 0:35 | Plant fittonia for your egg | the seed tray tags it |
| 1:30 | Wake the seed | |
| 2:00 | Tidy up the moss | |
| 3:30 | Hatch your egg | It's a ladybug! The ball is its reward |
| 4:00 | Play ball with Dotty | while the fittonia grows |
| 5:30 | Grow a plant all the way up | |
| 5:30 | Watch Dotty eat | the first graze |
| ~8:00 | Water a nibbled plant | its bites grow back |
| ~11:00 | Help Dotty grow up | 3 meals and Happy 3 |
| later | Get a trampoline, change a color, a trim | |

## Saves

No real players yet: no migrations. A save from before is fine to start fresh.
