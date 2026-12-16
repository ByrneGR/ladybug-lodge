# The carpenter ants: who they are, and a build as a little story

**Status: a storyboard, outside the app** (`docs/ant-build-story/`, open
its `index.html`). Once it reads right it goes into the game as data (below).

Agreed so far: the comedy is gentle (fumbles and "oops" faces, never big
falls or stars-round-the-head bonks), it's all physical (no speech, no
bubbles of words), they're NPCs (no tapping them: they just live in the
jar), and the build is as long as the story needs for now (we'll tune its
length later).

## Who they are

They're a double act: one uniform, opposite builds, opposite natures.
**Randy leads gruffly and Chip quietly makes it work.** Randy takes the
credit; Chip is secretly fine with that. Randy is never mean to him: bossy,
gruff, quietly proud of "his" crew.

### Randy, the foreman

An older ant, short and round: bushy gray brows set low over heavy-lidded
eyes, and a gray walrus mustache. Gruff on the outside and a kind soul
under it: he loves building things for the baby bugs, though he'd never
make a fuss about it. Sure of himself, and usually a little wrong about the
details.

- **How he moves:** steady and heavy, never hurried. He plods rather than
  struts, plants his feet, turns with his whole body, and stands with his
  hands on his hips. His gestures are curt: a short point, a nod.
- **His clumsiness (gentle):** he acts before he thinks. He lets go of
  things, steps where he shouldn't, and loses track of what his hands are
  doing. When it goes wrong he freezes a beat, knits his brows, grumbles
  "hmph" (`oops`) and shrugs it off.
- **His soft side:** he rarely smiles, so it counts when he does: a small
  one under his mustache (`content`) when the work's good, and a wink and a
  thumbs up for Chip at the very end.
- **Habits:** whistling while he works, looking his work over a beat too
  long, hitching up his trousers.

### Chip, the sidekick

Tall, gangly, anxious. He's the one who actually knows what he's doing, but
he'd never say so.

- **How he moves:** small and careful, elbows in and shoulders up. He takes
  short steps, starts to do something and hesitates, and glances at Randy
  before acting.
- **His shyness:** he flinches at every hammer strike, startles at sudden
  things (a little hop, arms up), and goes still with a bead of sweat when
  something goes wrong. When looked at, he tugs his hat brim down.
- **Quiet competence:** he double-checks everything and fixes Randy's
  mistakes when Randy isn't looking, then has a tiny proud moment and hides
  it.
- **Habits:** scratching his head, fiddling with his saw, sneezing, a small
  relieved exhale when something works.

## A build, beat by beat

Each beat is something a person watching can follow without words. The
thing's build frames (`build0` to `build3`, then `rest`) change as the beats
that make them land. Times are a first pass for the storyboard.

| | Beat | Randy | Chip | The thing |
|---|---|---|---|---|
| 1 | **Arrive** | plods in, plants his feet | follows a step behind | the makings in a pile (`build0`) |
| 2 | **Survey** (2s) | a curt point at the spot, hands on hips | takes out the blueprint, it's upside down; turns it round, nods | |
| 3 | **Measure, try 1** (4s) | crouches holding the tape's end; looks away, lets go | walks the tape out; it zips back into his case and he startles | a tape ribbon between them |
| 4 | **Measure, try 2** (5s) | wanders off whistling | hooks the tape on a pebble himself, walks it out, reads it, a tiny proud nod; reels it in | |
| 5 | **Mark** (4s) | pencils an X at each end, then looks it over | steps aside | two stakes pop up at the X's |
| 6 | **Legs** (5s) | hammers each side's legs in | crouches holding it steady, flinching at each strike | the legs go up (`build1`) |
| 7 | **Hoop** (3s) | hammers the joints; the hoop springs and he leans back, startled, then grumbles | saws and bends the hoop | the hoop on (`build2`) |
| 8 | **Leaf** (2s) | pulls the leaf over from his side | pulls from his | the leaf on (`build3`) |
| 9 | **Test** (2s) | presses the leaf, it springs his hands up; a small smile | phew | built (`rest`) |
| 10 | **Cheer, and off** | no hop: a wink and a thumbs up to Chip | hops for joy, wipes his brow | |

About 26 seconds of building after they arrive, at a brisk walk. The first
pass ran 70 (a third measuring try where the tape drooped between them,
Randy whacking his thumb, the leaf slipping); that was cut to make the
build three times quicker.

## What it needs

**New poses** (in `art/source/draw_carpenter_ants.py`, as data like the
rest), each also facing left:

- Randy: `hips`, `point`, `crouch` and `crouchlook` (holding the
  tape's end, then looking away as he lets go), `oops`, `shrug`, `mark1` and
  `mark2` (pencilling an X), `proud`, `surprised`, `pull1`, `pull2`
  (stumbling back), `press`, `sprung`.
- Chip: `blueprint` (upside down), `blueprint2` (turned round), `nod`,
  `tape1` and `tape2` (walking it out, case in hand), `tapehold`,
  `startle`, `sweat`, `hook` (crouched, hooking it on a pebble), `read`,
  `prouder` (a small proud nod), `hold` and `flinch` (holding a leg steady
  under the hammer), `pull`, `slip`, `poke`.
- Randy's new face: older and gruff, with bushy gray brows low on
  heavy-lidded eyes (`EYES_RANDY`) and a warm silver walrus mustache over every
  mouth (`STACHE`); his `oops` a grumbling "hmph" with knitted brows, his
  `happy` and the new `content` mood a small smile under the mustache
  (lids half down), `surprised` brows up and a little "o"; Chip's `flinch` (eyes squeezed, worried) and `shy` (eyes
  down, a small smile).
- Props in hand: a tape measure's case, the blueprint, a pencil.

**Props in the scene**, drawn on whole pixels: the tape's ribbon (taut,
sagging, zipping back), two stakes and their X's, the pebble.

**In the game** (done): the story is data, written once by
`art/pipeline/build_story.py` (its beats, each ant's keys, the props, each
frame's hand) into the trampoline's manifest (`story`) and
`docs/ant-build-story/img/story.js`, which the storyboard plays, adding the
walk in and the cheer and walk off that the game's visit does. In the game
it starts as they get to the spot (Survey) and ends as the thing is built
(Test); a `BuildShow` plays it pinned to the build's end, filling any time
left with more swings of the mallet on the last leg (its `loop`), so opened
partway through it's at the beat it's on, and one finished while the jar
was closed is just there. The trampoline's build is 36 s: 7 to 16 s to
come in by the ladder, by the plot, then 26 s of story; a plot at the back
plays it a little quicker to fit.
Beside a wall it plays mirrored if that keeps them from covering each
other, and the parts of it furthest out are drawn in so it stays on the
moss.

**Later:** stretch the build by more than hammering (a fidget, a tea break),
and stories for other things.
