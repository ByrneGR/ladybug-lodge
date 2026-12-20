# The window's days changing gently

The view through the window turns to a new day every ten minutes (**Days
through the window** in `CLAUDE.md`). It used to dissolve in over 8 s, each
coarse pixel turning at a random moment from a shuffled 64-cell tile: plain
white noise, which reads as a transition effect, not as the weather changing.

Every day is the same view pixel for pixel, recolored part by part
(`build_days.py`'s `parts`: sky, sea, hills, trees, roofs, walls, windows,
sand, rocks, the lighthouse). So the change can follow the world's own shapes
instead of noise.

## Phase 1: part by part, slowly, fading (done)

- **A turn order drawn from the view** (`build_days.py`'s `turns`, written to
  `assets/images/days/turns.png`: a coarse pixel each, its alpha the step it
  turns at). Not random: the sky turns from its top down to the horizon (so
  night falls from overhead); the sea from the horizon toward us; the far
  hills, then the town and beach from far to near (so snow settles over the
  land from the hills in); the lighthouse's tower with the land and its
  lantern near the end; each window on its own, scattered through the second
  half, like lights going on or off. Soft noise (`NOISE`) bends every front,
  so none is a straight wipe.
- **Fades, not speckle**: each coarse pixel fades from one day to the next
  over `Dissolve.blend` steps about its own (a quarter of the change), the day
  coming in added over the day going (`drawDays`). A 4 x 4 ordered dither was
  tried first: tidier than the noise, but still a checker of both days, so
  still grainy. The fade is smooth; the cost is that a pixel mid-fade is
  between the two days' colors, off their palettes, for a few seconds. Pixels
  stay crisp.
- **Slower**: `WindowDays.fade` goes from 8 s to 50 s, so the change is
  barely seen happening.
- Unchanged: what moves in the view switches halfway (`DayShown.shown`), the
  clouds turn with the sky (the same order), Reduce Motion cuts at once.

## Phase 2: each day arrives its own way

The moving layers keyed to the sweep, not just its share:

- **Night**: stars come out one at a time as the sky's sweep passes them,
  windows light one by one (already their own moments in the order), the
  lamp comes on near the end; leaving night, the reverse.
- **Snow**: the snowfall starts before the view turns; snow settles from the
  treetops and ridges down (`tops`).
- **Rainbow**: the sky clears first, the bow fades in band by band from its
  crown, last.

Maybe an order per pair of days (night falling from the zenith, morning
lightening from the horizon) if one order doesn't suit every change.
