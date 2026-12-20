# Dewdrops: a bank and a shop

*Built: the wallet, what pays, prices in the manifests, the shop, the balance on screen. Next: play it through in a fresh build and tune the numbers.*

(Nectar is the second currency, shown beside the dew and spent hand-feeding babies: see `nectar-plan.md`.)

The game's main currency is the **dewdrop** (the design's word for money; "coins" in the request). Dew piles up in the bank as you care for the jar, and things in the shop cost it. It paces the milestones: a new plant or a new bug is something you save up for, so each one lands as a little goal rather than all at once.

Nothing is ever taken away: dew is only spent on what the player picks. Caring is never charged for (watering, feeding, raking and painting stay free).

## The trickle (removed 2026-12-19)

The trickle is gone: nothing comes in by itself, open or away, and dew is earned only by caring and milestones. What follows is how it used to work.

Dew is always coming in, a lot faster while you're playing:

- **While the jar is open:** one every **20 seconds** of real time (3 a minute, 180 an hour). It's real time, so the debug play speed doesn't change it, and a long frame (the app in the background) counts at most a second.
- **While it's closed:** one every **10 minutes**, for up to **8 hours** away (48 at most), paid as the jar opens ("12 dewdrops gathered while you were away"). The time it's paid up to is saved (`paidUntil`), so it's never paid twice.

So an evening's play is worth far more than a night away, but coming back always finds a little waiting.

## What pays on top

Small, frequent amounts for the everyday care, bigger ones for the moments. All in `Earnings` (`lib/world/wallet.dart`).

| What | Dew | Why |
|---|---|---|
| Watering a plant | 1 | the core loop: always worth a drop |
| A seed sprouts | 2 | on top of its watering |
| A plant reaches a stage | 3 | the moment you watched for |
| A plant is grown | 8 | instead of the 3: the big one |
| An egg hatches | 5 | |
| Feeding a bug | 1 | |
| A bug grows up a stage | 12 | the biggest moment there is |
| Raking a plot clear | 2 | the daily chore pays a little |

A first jar starts with **20**: enough for either seed from the first minute, so the first thing the shop shows is a choice, not a wait. It's a third of the egg's price, so a second bug is still saved up for. (It started with 5, so the first plant was earned at about 2:30; with the egg now hatched by hand in seconds and the moss starting bare, the early minutes paid less than planned, and a shop of dimmed seeds was the first thing a new player saw.)

It also starts with **6 nectar**: the first baby's three sips and a second egg's three. A grown plant makes its first drop only after half an hour or more of wet soil (the fittonia's 0.5h, the fern's 0.75h), so without the spare three a second egg bought in the first session would hatch into a baby nobody could feed for a while.

## What it costs

Prices are data: each manifest's `price` (dew); a kind with none isn't sold.

| Item | Price |
|---|---|
| Fittonia seeds | 15 |
| Fern seeds | 20 |
| Mushroom (shelved) | 25 |
| Ladybug egg | 60 |

## How it paces the first session

- **From 0:00**: 20 to start buys either seed. Say the fittonia (15), the ladybug's cheaper food.
- **By 3:00** (the second plant): the 5 left, the trickle (9), two fern waterings (2), the hatch (5), the first feeding (1) and the fern's fiddlehead (3) make 25. The fern is 20. ✓
- **After**: the trickle (3 a minute playing, up to 48 a night away), the baby growing up (12), stages on hour timers (3 each, 8 grown) and the daily raking (2–6) save toward the **second ladybug egg (60)**: about 20 minutes of play, or a night away and a little play. A grown ladybug's food, the fittonia, is cheapest on purpose.

## The pieces

1. **`Wallet`** (`lib/world/wallet.dart`): the balance, saved in its own `wallet` section (`{"dew": n}`); `fromJson` never throws, a first jar is `Wallet.starting`. `earn` and `spend` (refused if it can't afford it). `Earning`: what paid, for the screen.
2. **The game pays and charges** (`TerrariumGame(wallet:, onWalletChanged:, onEarned:)`): at the moments above, and `plantOn` charges the kind's price as a seed is planted (refusing with "Need 5 more dewdrops" if short). A jar given no wallet (the stress test, most tests) neither pays nor charges.
3. **Buying an egg** (`TerrariumGame.buyEgg`): charged, and a new egg arrives on a free path node, waiting to hatch like the first. At most `TerrariumGame.mostCritters` bugs.
4. **The shop** (`_Shop` in `lib/terrarium_screen.dart`): the seed tray grows prices; tapping the bank opens the whole shop (seeds and eggs). One you can't afford is shown dimmed with how many more it needs.
5. **The bank** (`_Bank`): a little pill at the top left with a pixel dewdrop and the balance; each earning floats up a "+3" beside it and the count ticks.
6. **The nudge** only pulses Plant when there's a plant the player can afford.

## Things to decide

- The name: dewdrops (the design's) or coins.
- Whether décor (bought, per the planter blueprint) joins the shop next; it slots in as another section.
