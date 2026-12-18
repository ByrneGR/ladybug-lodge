# The terraced planter: source

`blueprint.png` (887 × 1774) is the whole screen as painted: the room, the
window and its seaside view, the ceramic planter, its three moss terraces, the
pebble walls and stairs, and the tatami. Its detail matches the game's grain,
so `build_planter.py` takes the room, the window's view and the planter
straight from it, shrunk to 352 wide (about 2.5 of its pixels per game pixel).
The moss, the walls and the stairs are drawn from data. See
`docs/terraces-plan.md`.

How it was made: the chosen painting had a blossom branch and a glass wind chime
in the window. An image edit removed them, but the edit also re-rendered the
whole picture about a quarter softer and paler, which loses its outlines at game
scale. So `blueprint.png` is the original painting with only the window's sky
where the branch and chime were taken from the edit, tone-matched to the sky
around it. Everything else is the original's pixels.

`dusk_reference.webp` (1448 × 1086) is a painting of the town at dusk, a
reference for the dusk view's colors only (its houses and hills don't line up
with ours). It was the dusk view's first source; `art/pipeline/build_days.py`
now recolors the midday view part by part in hand-picked colors (a backlit,
hazier town under a setting sun), so the dusk window shows the same town.

`window_view.png` (1448 × 1086) is the view through the window, painted for
its taller shape (the window is `WINDOW_GROW` rows taller than in
`blueprint.png`, up into the room). `build_planter.py` crops it from its top
to the opening's shape (272 × 199 game pixels) and shrinks it onto the grid in
place of the blueprint's view. Its clouds sit above the horizon with clear sky
round them, so they can be lifted off to drift (`CLOUD_ROWS`; the lighthouse is
kept out, `CLOUD_KEEP_OUT`).
