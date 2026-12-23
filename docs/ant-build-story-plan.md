# The carpenter ants: who they are, and a build as a little story

**Status: in the game**, for the trampoline, the bed and the waterfall
(`docs/features/things.md`, **Building**). `docs/ant-build-story/index.html`
plays all three outside it. What follows is the plan as it was first agreed;
**The acting pass** at the end is what they do now.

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
| 1 | **Arrive** | skips in grinning | skips in a step behind, grinning | the makings in a pile (`build0`) |
| 2 | **Survey** (1.4s) | a point at the spot, hands on hips | checks the blueprint, nods | |
| 3 | **Measure** (3.5s) | crouches holding the tape's end, pencils an X | walks the tape out, reads it, sets a stake; it reels in | a tape ribbon between them, X marks and stakes |
| 4 | **Legs** (6.5s) | hammers each side's legs in | crouches holding them steady, flinching a little | the legs go up (`build1`) |
| 5 | **Hoop** (3.5s) | hammers the joints; it springs into place and he beams | saws the hoop to length, then drills its joints | the hoop on (`build2`) |
| 6 | **Leaf** (1.6s) | pulls the leaf over from his side | pulls from his | the leaf on (`build3`) |
| 7 | **Test** (1.9s) | presses the leaf, it springs his hands up; a smile | phew | built (`rest`) |
| 8 | **Cheer, and off** | no hop: a wink and a thumbs up to Chip | hops for joy, wipes his brow | |

About 18 seconds of building after they arrive, at an easy stroll with
mallet swings of about 0.8s. The first pass ran 70 (a third measuring try,
Randy whacking his thumb, the leaf slipping), then 26 with the tape fumbles
and an upside-down blueprint, played too fast to read; the fumbles were cut
so the build is smooth and carefree, and the silliness moved to their
grinning, skipping walk over.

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

## The acting pass

The first version in the game filled a long build with one swing of the
mallet, over and over, and its poses snapped from one to the next. Now:

- **Every thing has a story**, and a longer build fills up with gags in
  place of the loop, different ones each time.
- **Moves have weight:** a wind-up before, a smear through the fast part, a
  squash as it lands, and hats, antennae and saw settling after.
- **Faces think first:** eyes go to a thing before the body does, and each
  takes the other in. Randy's are set, smug, straining, caught out; Chip's
  nervous, wincing, relieved, quietly pleased.
- **The comedy's still gentle:** a big swing that misses, a hat over the
  eyes, a yawn that spreads, never a hard fall.

## The crew pass

The acting was good, but what they did didn't add up: Chip sawed thin air,
the hoop appeared because a mallet landed, tools came from nowhere and the
gags all came at once in the middle. Now it's told as a job of work:

- **Everything's fetched.** The makings are real pieces that are carried,
  cut, passed and put in place, and they run out as they're used.
- **Two jobs, not two performers.** Randy has the site and the fixing, Chip
  the makings and the cutting. They face each other across it.
- **One thing leads to the next:** clear, measure, cut, bring, hold, fix,
  check. When one waits it's for the other, and he does something useful.
- **A gag belongs to a job** (the thumb to the hammering, the sneeze to the
  sawdust).

**Later:** stories for other things as they come.
