# Nectar: babies are hand-fed, grown bugs graze

*Built: the nectar jar (6 starting drops since 2026-12-14, two babies' sips; 3 at first, a cap of 10, on the bank's pill), sips (the ladybug's baby takes 3), the Feed tool for babies only, and the card's sip slots; grazing, with the fittonia's bites (grown bugs arrive full, walk to a grown fittonia when hungry and take a bite, and catch up while away), its card note and the leaf bubble. Then nectar from plants, changed from below by choice: every grown plant makes it, and only while its soil is wet (see "Built: nectar from wet soil"). Not yet: the drop arcing from the jar into the mouth.*

Today the Feed button pours nectar from nowhere, so the garden and the nursery are two separate games. This plan ties them together. What you grow decides what you can raise. Raising a bug becomes two kinds of feeding, one for each half of its life:

- **Babies are hand-fed nectar.** It's close-up and hands-on: you pick up a drop and feed one bug. Babies eat only nectar.
- **Grown bugs graze.** They walk to a grown plant of a kind they eat and take a bite out of it by themselves. Your part is keeping that plant grown and watered. Grown bugs eat only grown plants, only of the kinds in their manifest's `eats`, and never nectar.

So the player starts as the nurse and ends up as the gardener as the bug grows up. That matches the first session's hand-off to the idle game.

## Nectar

**Nectar is the second currency.** It shows on the bank's pill right beside the dewdrops: a gold drop and a count. It's spent on hand-feeding babies, a drop a sip. Nothing in the shop is priced in it yet; that can come later.

- **Where it comes from.** A grown fittonia (below). A ready plant shows a little golden drop at its top. Picking it gives 1.
- **Water makes more.** The drop refills on its own, dry or wet, so a player who only picks never runs dry. If the plant's soil was wet while its drop refilled, the pick gives 1 more (from v1). So a grown fittonia wants water now and then (`canWater` when it's dry and refilling), which gives watering a grown plant a purpose beyond regrowing bites.
- **Picking it.** Tapping a plant outside any tool picks its drop into the jar if one is ready, and opens its card if not (as in v1). The drop floats up into the jar's count the way dewdrops float into the bank ("+1"). The card shows "Nectar ready" or "Nectar in 40m" under its soil note.
- **Nectar runs** (v1's `HarvestRun`, the twin of the `WateringRun` we already have). Picks within `NectarRun.gap` of each other make a run. Each one floats a bigger drop and gives a firmer tap. From the third, gold beads trail behind it. At `cheerAt`, the nearest bugs cheer, and the run's "+N" is pulled into the jar at the end.
- **The cap.** The jar holds `Pantry.most` (10) drops. When it's full, plants keep their drops until there's room. Nothing goes to waste, so there's nothing to fret about.
- **The first jar** starts with `Pantry.startingNectar` (3) drops, enough for the first baby's sips in the first session, before any fittonia is grown. It has no other new plant: the first jar stays the fern alone.
- **Saved** in the `wallet` section beside the dew (`{"dew": 5, "nectar": 3}`). `fromJson` never throws, and a wallet saved without nectar has none (an old jar won't have a baby that needs it).

### Which plants make it

No new plants for now. Nectar comes from a kind we have: **the grown fittonia.** Real fittonias send up little flower spikes. The fern never flowers and makes none.

- The fittonia's manifest gets `nectar` (`{"refillHours": 1}`), on its last stage only. The fern's gets none. Any kind can get `nectar` later, so a flowering plant bought later slots in with no code.
- The drop is an effect drawn at the plant's top (`NectarDrop`, palette golds on whole coarse pixels, like the watering guide's drop), so no new plant art is needed. A small flower spike on the grown fittonia's look can come later as polish.
- So the fittonia does both jobs: babies drink its nectar, and grown ladybugs nibble its leaves. One plant ties the nursery and the garden together. It's already the cheapest seed (15) and the one the nudge offers first.

## Babies: sips

Today one feeding fills a belly for 8 hours and the baby grows up after 8 minutes fed, so a single tap raises it. For hand-feeding to be something the player does, a baby stage takes **several sips**, the way a plant's stage takes several waterings.

- A baby stage's manifest gives its `sips` (the ladybug's baby: 3). Each sip keeps it fed for its share of the stage (`growHours / sips`: 2m40s for the baby), then it's hungry again. `Nursling.fed` fills the belly for that share in place of `bellyTime` while it's a baby. Fed time still grows it, so nothing about stages changes.
- A hungry baby shows its hunger bubble as it does today and simply waits. Nothing is lost.
- **The bug card** shows one slot per sip, like the plant card's watering slots (`_WateringSlots`): done ones full, the one it's on draining, the rest faint. "Hungry · Needs nectar", "Fed · Hungry again in 1m".

### The Feed tool

The Feed tool is now for babies only:

- It's dimmed with "No nectar yet" when the jar is empty (or "Grow a fittonia for nectar" if none is planted), and "Nobody's hungry" when no baby wants a sip.
- Taken out, only hungry babies glow and hold still (grown bugs never do). A tap on one spends a drop from the jar and plays the sip as it does now: gulp, munch, hearts. The drop now arcs down out of the jar's counter into its mouth (v1's catch) instead of appearing over its head, so it's plain where the nectar went.
- A tap on a grown bug while it's out says "Grown-ups find their own food".

## Grown bugs: grazing

This is the eating habit already planned in `art/studies/ladybug_eating/`. The ladybug's `reach`, `chomp` and `tug` frames and the plants' `bites` exist already.

- **Hunger.** A grown bug has a belly too (`Nursling`, as now). One bite fills it for `biteFill` (4 hours). When it's empty it's hungry.
- **Going to eat.** A hungry grown bug on the ground, not busy, picks the nearest grown plant of a kind in its `eats` with a bite left on a side it can reach (`Plot.eatAt`). It walks to that eating spot (`TerrariumMap.spotNode`), faces the plant, then reaches, chomps and tugs. The plant loses a bite from that side (`TerrariumGame.bite`, which pops it and saves it), and the bug chews and beams. Critters nearby notice.
- **Nothing to eat.** If no plant it eats is grown, or every one is eaten down, it just waits. Now and then it visits a plant it eats with its curious face, and shows a hunger bubble with a little leaf in place of the drop. Nothing bad happens. Its card says "Hungry · Looking for a grown fittonia".
- **While you're away** (from v1). Grazing is caught up whenever the jar's clock catches up: at load and at each grow check. A grown bug that went hungry while the jar was closed ate a bite of a plant it eats then, if there was one. This is laid out the way `Overgrowth.catchUp` lays out what's due: worked out from times, seeded, and never more than its belly allows. So a plant may open with bites out of it, and the bug full.
- **What the player does.** They keep food plants grown and watered. A nibbled plant wants water (`needsRegrowing`), and watering it grows the bites back, one per hour of wet soil. Watering is how you feed grown bugs, with no new button.
- **Never** in the air, mid-cheer or mid-flutter. Not with the Feed tool out either: it holds still like everyone else. With Reduce Motion it still walks over and eats; the bite's pop is skipped.

### Fittonia needs bites

The ladybug eats the fittonia, but only the shelved mushroom has bites today. The fittonia needs:

- a `bites` section in `fittonia.json` (`perSide` 2, `regrowHours` 1);
- bitten looks drawn by `draw_fittonia.py`: round notches in its outer leaves, eaten from the outside in, so its curl stays whole, then built by `build_plants.py`.

A test already checks that every kind a bug `eats` is a real plant. Add one checking that every such kind has `bites`.

## What we take from v1, and what we leave

v1 (`little-critters`, `lib/feeding.dart`, "Plants are the pantry") had all of this in some form. We take its shape and leave its extras.

**Taken:**
- Nectar comes from plants: a flowering kind's grown plant. A golden drop on the plant, tapped to pick, with the card opening instead when there's no drop. A capped jar (v1's held 12), and a full jar leaves drops on the plants.
- 1 a pick, and 1 more if the plant was wet while it refilled.
- Nectar runs, the twin of watering runs.
- The drop arcing from the counter into the bug's mouth.
- Babies fed by hand; past that, bugs eat their food plants by themselves, even while you're away.
- A different hunger bubble for grazers than for babies (v1's was a fork and knife; here it's a leaf).

**Changed:**
- **Bites.** In v1, watering a food plant filled it to 2 bites (4 grown), at any stage. Here only a grown plant is eaten, and its bites grow back while its soil is wet, as already built.
- **What a bug eats.** v1 had food groups (mushrooms, leaves, flowers), and its ladybug ate flowers. Here each kind lists plant ids (`eats`), and the ladybug eats the fittonia. Groups can come back once there are enough plants to want them (`eats: ["leaves"]`).
- **Which plants.** v1's nectar came from flowers bought for it (its starter was an African violet). Here it comes from the grown fittonia, the plant the ladybug also eats, and the first jar has no flower. Only grown plants make nectar, so v1's extra drop for a grown plant is folded into the one rule.
- **What eating does.** In v1 each bite grew a bug a sixth of a stage. Here grown bugs have no stage left to grow into, so a bite only fills its belly.

**Left out:**
- **Treats.** v1 let older bugs take nectar as a treat. Here only babies eat nectar.
- **Meal prices.** In v1 a meal cost 1 to 5 nectar depending on the bug. Here a sip is one drop. A per-kind `sipCost` can come later if a bigger bug wants it.
- **The guided first-life card** that paid coins for each step. Here the nudge and hints do that job.

## How it plays in the first session

Against `first-session-plan.md`:

| Time | Change |
|---|---|
| 0:40 | The baby's first sip uses one of the 3 starting drops. Hungry again at about 3:20. |
| ~3:20 | Second sip, between sowing and watering the fittonia. |
| ~6:00 | Third sip, near the fern's crook. |
| ~9:00 | Grown up, its first flight. It arrives full. |

The baby's three sips add a plate that comes back every few minutes, which is exactly what the timeline wants. The jar is empty by the end of the session. The fittonia planted at 2:30 reaches its mound at about 9:30 and is grown hours later, so on the player's next visit it has nectar to pick and leaves for the grown ladybug: its first meal and the jar's first refill land together. The next egg (60 dew) is a day or two away, by which time the jar has had time to fill.

## The pieces

1. **The nectar jar** (`lib/world/wallet.dart`, or a small `Pantry` beside it): count, cap, starting drops, save. The bank's pill gets a second little counter with a pixel nectar drop (`NectarIcon`).
2. **Nectar plants** (`PlantType.nectar`, `Plant.nectarReady(now)` from its last pick, and how long it was wet since then for the bonus, saved as `pickedAt` in the garden): `nectar` in `fittonia.json`, the `NectarDrop` effect, the tap that picks (or opens the card), nectar runs, a line on the card.
3. **No new plant** for now (see above). A flowering kind can join later by adding `nectar` to its manifest.
4. **Sips** (`CritterStage.sips`; `Nursling.fed` takes the stage's share): the card's slots, and the Feed tool's babies-only rules and messages.
5. **Grazing** (`Wander.graze`, a habit like `visit`; `TerrariumGame` keeps track of which bites are taken): the walk, the reach, chomp and tug frames, the bite, and the leaf hunger bubble. Grown bugs gain bellies.
6. **Fittonia bites**: art and manifest.
7. **The nudge** (`toolToNudge`): Feed pulses for a hungry baby only when the jar has nectar. A ready drop with room in the jar gets a gentle glint on the plant, not a button pulse, since there's no tool for picking.
8. **CLAUDE.md** and `money-plan.md`: nectar is the second currency, beside dewdrops.

Build order: 4 and 1 first (sips from the starting drops, so the first session works without any flower), then 6 and 5 (grazing), then 2 (where more nectar comes from).

## Things to decide

- **Shared plants.** Two grown bugs that eat the fittonia take turns at one plant (the eating spots are its sides) and may eat it down quickly. With `perSide` 2 and a 4-hour belly, one fittonia feeds about one bug. That's a reason to plant more, which is fine, but it's worth checking in play.
- **Does nibbling stop nectar?** A fittonia with bites out of it could still make nectar (simplest), or only once it's whole again. Simplest first.

## Decided

- Only babies eat nectar; grown bugs eat only grown plants, of the kinds in their `eats`.
- Nectar is a second currency beside dewdrops, shown on the bank and capped at 10; it's spent on babies' sips.
- Tapping a plant picks its drop if one is ready, and opens its card if not.
- Grazing pays nothing: watering the nibbled plant already pays a dewdrop.
- A grown bug arrives full, so the first session ends on its flight; it's hungry 4 hours of play later.
- No new plants at this stage: nectar comes from the grown fittonia, and the first jar starts with the fern and 3 drops, no flower.

## Testing

- Sips: a baby takes `sips` feedings to grow up and is hungry between them; the Feed tool ignores grown bugs and refuses an empty jar.
- The jar: it caps, it never goes below zero, and it saves and loads (including a wallet saved without nectar).
- Nectar plants: only a grown fittonia makes it, never the fern; a drop refills dry or wet; a pick gives 1, with 1 more if it was wet while refilling; a full jar leaves it on the plant; a tap picks a ready drop and otherwise opens the card.
- Grazing while away: a jar opened after hours has bites taken and bellies filled, never more than the bellies allow, and the same however the catch-up is split.
- Grazing: a hungry grown bug walks to an eating spot of a kind it eats and takes a bite from that side; it ignores plants that aren't grown or aren't its food, and nectar; it waits when there's nothing.
- Manifests: every `eats` kind has `bites`, and every `sips` is on a non-egg stage.

## Built: nectar from wet soil

Changed from the plan above: **every kind of plant makes nectar once grown, and only while its soil is wet.** It's what keeps the player watering grown plants. There's no "1 more if wet" bonus and no refill on dry soil: a drop takes its kind's `refillHours` of wet time (the fittonia 0.5, the fern 0.75), the plant holds one, and once it's picked a dry plant wants water again. Nectar runs and the flower spike are still to come.
