# Tool bar slots

The tool bar's tools come up one at a time (**Getting a home ready**), but
the bar was a centered `Wrap` in `JarTool` order: each new tool pushed the
rest aside, and one that came up early in the enum (Water after Rake, say)
slid in between them. Nothing stayed put, so a player couldn't learn where
a tool lives.

## The rule

Every tool has one place on the bar for good, whether the others have come
up yet or not. A tool coming up never moves another.

## How

- **Fixed rows** (`JarTool.rows`): the bar is two rows of slots, built from
  the bottom up, since the bar is anchored to the screen's bottom. A row on
  top appearing never moves the one under it.
  - Bottom row, the first tools in the order they come up: Plant, Water,
    Rake, Paint, Move.
  - Top row, the later ones: Terrain, Shears, Mist (and Feed, when nectar's
    unshelved).
- **Five across at most**, so a row fits an iPhone SE's width (5 × 56 + 4 ×
  14 = 336 of its 343 points). A narrower screen scales the bar down whole
  rather than wrapping, so the slots never reflow.
- **Empty slots** in a row that's up show as a faint socket (the button's
  wood at low alpha, no icon, not tappable, hidden from screen readers), so
  the gap reads as a tool rack waiting to be filled, not a layout bug. A row
  with nothing up isn't drawn at all, so a first jar's bar is one row high.
- A shelved tool (Feed) has no slot and no socket.
- The top row sits centered over the bottom one, on the same spacing, so
  its three slots line up with the bottom row's middle three.

## Tests

- Every tool in play is in exactly one row, no row is longer than five,
  Plant is first in the bottom row.
- In the app, a button's position doesn't change as other tools come up.
